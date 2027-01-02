begin;

-- Allow event creators to configure between 1 and 50 questions per live room.
alter table quiz_private.rooms
  drop constraint if exists rooms_questions_check;

alter table quiz_private.rooms
  add constraint rooms_questions_check
  check (jsonb_typeof(questions) = 'array' and jsonb_array_length(questions) between 1 and 50);

create or replace function quiz_private.validate_room_questions(p_questions jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_q jsonb;
  v_o jsonb;
  v_tr text;
  v_en text;
  v_key int;
  v_opts jsonb;
  v_out jsonb := '[]'::jsonb;
  v_opt_cnt int;
  v_distinct_tr int;
  v_distinct_en int;
begin
  if p_questions is null
     or jsonb_typeof(p_questions) <> 'array'
     or jsonb_array_length(p_questions) not between 1 and 50 then
    raise exception 'invalid questions';
  end if;
  for v_q in select value from jsonb_array_elements(p_questions) loop
    if jsonb_typeof(v_q) <> 'object'
       or jsonb_typeof(v_q->'text') <> 'object'
       or jsonb_typeof(v_q->'opts') <> 'array'
       or jsonb_array_length(v_q->'opts') <> 4
       or jsonb_typeof(v_q->'key') <> 'number' then
      raise exception 'invalid question';
    end if;
    v_tr := btrim(coalesce(v_q->'text'->>'tr', ''));
    v_en := btrim(coalesce(v_q->'text'->>'en', ''));
    if length(v_tr) not between 1 and 600 or length(v_en) not between 1 and 600 then
      raise exception 'invalid question text';
    end if;
    v_key := (v_q->>'key')::int;
    if v_key not between 0 and 3 then
      raise exception 'invalid key';
    end if;
    v_opts := '[]'::jsonb;
    v_opt_cnt := 0;
    for v_o in select value from jsonb_array_elements(v_q->'opts') loop
      if jsonb_typeof(v_o) <> 'object' then
        raise exception 'invalid option';
      end if;
      if length(btrim(coalesce(v_o->>'tr', ''))) not between 1 and 240
         or length(btrim(coalesce(v_o->>'en', ''))) not between 1 and 240 then
        raise exception 'invalid option text';
      end if;
      v_opts := v_opts || jsonb_build_object(
        'tr', btrim(v_o->>'tr'),
        'en', btrim(v_o->>'en')
      );
      v_opt_cnt := v_opt_cnt + 1;
    end loop;
    if v_opt_cnt <> 4 then
      raise exception 'invalid options';
    end if;
    select count(distinct lower(elem->>'tr')), count(distinct lower(elem->>'en'))
    into v_distinct_tr, v_distinct_en
    from jsonb_array_elements(v_opts) as elem;
    if v_distinct_tr <> 4 or v_distinct_en <> 4 then
      raise exception 'duplicate options';
    end if;
    v_out := v_out || jsonb_build_object(
      'text', jsonb_build_object('tr', v_tr, 'en', v_en),
      'opts', v_opts,
      'key', v_key
    );
  end loop;
  return v_out;
end;
$$;

-- Strict competition mode: expose answered status (never the choice or key) during question phase
create or replace function quiz_private.room_payload(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_r quiz_private.rooms;
  v_q jsonb;
  v_players jsonb;
  v_answered_count int := 0;
  v_player_count int := 0;
  v_left int := 0;
  v_res jsonb;
begin
  select * into v_r from quiz_private.rooms where code = p_code;
  if not found then
    return null;
  end if;
  select
    coalesce(jsonb_agg(
      jsonb_build_object(
        'id', m.member_id,
        'player', m.player,
        'name', m.name,
        'key', m.chat_key,
        'score', m.score,
        'ready', m.ready,
        'verified', m.verified,
        'answered', (m.current_answer is not null),
        'links', m.links
      )
      order by m.member_id
    ), '[]'::jsonb),
    count(*)::int,
    count(*) filter (where m.current_answer is not null)::int
  into v_players, v_player_count, v_answered_count
  from quiz_private.room_members m
  where m.room_code = p_code;

  v_res := jsonb_build_object(
    'type', 'state',
    'title', v_r.title,
    'phase', v_r.phase,
    'round', v_r.round_idx,
    'total', jsonb_array_length(v_r.questions),
    'epoch', v_r.epoch,
    'players', v_players,
    'playerCount', v_player_count,
    'answeredCount', v_answered_count
  );

  if v_r.phase in ('question', 'reveal') then
    v_q := v_r.questions->v_r.round_idx;
    if v_r.phase = 'question' and v_r.question_deadline is not null then
      v_left := greatest(0, floor(extract(epoch from (v_r.question_deadline - now())) * 1000)::int);
    end if;
    v_res := v_res || jsonb_build_object(
      'text', v_q->'text',
      'opts', v_q->'opts',
      'left', v_left
    );
    -- Never reveal the correct answer key before reveal phase (after timer expires).
    if v_r.phase = 'reveal' then
      v_res := v_res || jsonb_build_object('key', (v_q->>'key')::int);
    end if;
  end if;
  return v_res;
end;
$$;

-- True competition mode: do NOT reveal the answer early even if everyone answers before the timer ends.
create or replace function public.quiz_room_answer(p_code text, p_round int, p_choice int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_r quiz_private.rooms;
  v_state jsonb;
begin
  select * into v_r from quiz_private.rooms where code = v_code and expires > now() for update;
  if not found then
    raise exception 'unavailable';
  end if;
  perform 1 from quiz_private.room_members where room_code = v_code and player = v_player for update;
  if not found then
    raise exception 'unavailable';
  end if;

  if v_r.phase = 'question'
     and p_round = v_r.round_idx
     and p_choice between 0 and 3
     and v_r.question_deadline is not null
     and now() < v_r.question_deadline then
    update quiz_private.room_members
    set current_answer = p_choice, last_seen = now()
    where room_code = v_code and player = v_player and current_answer is null;
  end if;

  v_state := quiz_private.room_payload(v_code);
  perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
  return v_state;
end;
$$;

commit;
