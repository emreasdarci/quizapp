begin;

create schema if not exists quiz_realtime;
revoke all on schema quiz_realtime from public, anon, authenticated;
grant usage on schema quiz_realtime to authenticated;

create table quiz_private.rooms (
  code text primary key check (code ~ '^[A-Z0-9]{6}$'),
  host_player uuid references quiz_private.players(player) on delete set null,
  title text not null check (length(btrim(title)) between 1 and 150),
  limit_players int not null check (limit_players in (2, 12)),
  phase text not null check (phase in ('lobby', 'question', 'reveal', 'finished', 'aborted')),
  round_idx int not null default 0 check (round_idx >= 0),
  questions jsonb not null check (jsonb_typeof(questions) = 'array' and jsonb_array_length(questions) between 1 and 15),
  question_deadline timestamptz,
  reveal_until timestamptz,
  epoch int not null default 1 check (epoch >= 1),
  created_at timestamptz not null default now(),
  expires timestamptz not null
);
create index rooms_expires_idx on quiz_private.rooms(expires);
create index rooms_host_idx on quiz_private.rooms(host_player) where host_player is not null;
alter table quiz_private.rooms enable row level security;

create table quiz_private.room_members (
  room_code text not null references quiz_private.rooms(code) on delete cascade,
  member_id text not null check (length(member_id) between 1 and 40),
  player uuid not null references quiz_private.players(player) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 40),
  chat_key text not null check (chat_key ~ '^[A-Za-z0-9+/]{43}=$'),
  links jsonb not null default '{}'::jsonb check (jsonb_typeof(links) = 'object'),
  ready boolean not null default false,
  verified boolean not null default false,
  score int not null default 0,
  current_answer int check (current_answer between 0 and 3),
  last_seq int not null default 0,
  last_chat_at timestamptz,
  muted_ids text[] not null default '{}'::text[],
  joined_at timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  primary key (room_code, member_id),
  unique (room_code, player),
  unique (room_code, chat_key)
);
create index room_members_player_idx on quiz_private.room_members(player);
alter table quiz_private.room_members enable row level security;

create table quiz_private.room_link_consents (
  id bigint generated always as identity primary key,
  player uuid not null references quiz_private.players(player) on delete cascade,
  member_id text not null check (length(member_id) between 1 and 40),
  version text not null,
  networks text[] not null,
  withdrawal boolean not null default false,
  created_at timestamptz not null default now()
);
create index room_link_consents_player_idx on quiz_private.room_link_consents(player);
create index room_link_consents_created_idx on quiz_private.room_link_consents(created_at);
alter table quiz_private.room_link_consents enable row level security;

create function quiz_private.require_player(p_lock boolean default false)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_player uuid;
begin
  if v_uid is null then
    raise exception 'unauthenticated';
  end if;
  if not exists (
    select 1
    from auth.users
    where id = v_uid
      and email_confirmed_at is not null
      and (banned_until is null or banned_until < now())
  ) then
    raise exception 'unverified';
  end if;
  insert into quiz_private.players(owner) values (v_uid) on conflict do nothing;
  if p_lock then
    select player into strict v_player
    from quiz_private.players
    where owner = v_uid and not suspended
    for update;
  else
    select player into strict v_player
    from quiz_private.players
    where owner = v_uid and not suspended;
  end if;
  return v_player;
end;
$$;

create function quiz_realtime.can_access(p_topic text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_player uuid;
  v_code text;
begin
  if v_uid is null or p_topic is null then
    return false;
  end if;
  select player into v_player
  from quiz_private.players
  where owner = v_uid and not suspended;
  if v_player is null then
    return false;
  end if;
  if p_topic like 'dm:%' then
    return exists (
      select 1
      from quiz_private.devices d
      where d.address = substring(p_topic from 4)
        and d.player = v_player
    );
  elsif p_topic like 'room:%' then
    v_code := substring(p_topic from 6);
    return exists (
      select 1
      from quiz_private.room_members rm
      join quiz_private.rooms r on r.code = rm.room_code
      where rm.room_code = v_code
        and rm.player = v_player
        and r.expires > now()
    );
  end if;
  return false;
end;
$$;

drop policy if exists "quiz_realtime_select" on realtime.messages;
create policy "quiz_realtime_select"
on realtime.messages
for select
to authenticated
using (quiz_realtime.can_access((select realtime.topic())));

create function quiz_private.validate_room_links(p_links jsonb, p_consent text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_k text;
  v_val jsonb;
  v_s text;
  v_clean jsonb := '{}'::jsonb;
  v_count int := 0;
begin
  if p_links is null or p_links = '{}'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_links) <> 'object' then
    raise exception 'invalid links';
  end if;
  for v_k, v_val in select key, value from jsonb_each(p_links) loop
    if v_k not in ('Instagram', 'TikTok', 'X', 'YouTube', 'Letterboxd', 'Twitch') then
      raise exception 'invalid network';
    end if;
    if jsonb_typeof(v_val) <> 'string' then
      raise exception 'invalid handle';
    end if;
    v_s := regexp_replace(btrim(v_val#>>'{}'), '^@', '');
    if length(v_s) = 0 then
      continue;
    end if;
    if v_s !~ '^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,39}$'
       or position('..' in v_s) > 0
       or right(v_s, 1) = '.' then
      raise exception 'invalid handle';
    end if;
    v_clean := v_clean || jsonb_build_object(v_k, v_s);
    v_count := v_count + 1;
    if v_count > 6 then
      raise exception 'too many links';
    end if;
  end loop;
  if v_clean <> '{}'::jsonb and p_consent is distinct from 'social-room-v1' then
    raise exception 'consent required';
  end if;
  return v_clean;
end;
$$;

create function quiz_private.validate_room_questions(p_questions jsonb)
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
     or jsonb_array_length(p_questions) not between 1 and 15 then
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

create function quiz_private.room_payload(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_r quiz_private.rooms;
  v_q jsonb;
  v_players jsonb;
  v_left int := 0;
  v_res jsonb;
begin
  select * into v_r from quiz_private.rooms where code = p_code;
  if not found then
    return null;
  end if;
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', m.member_id,
      'player', m.player,
      'name', m.name,
      'key', m.chat_key,
      'score', m.score,
      'ready', m.ready,
      'verified', m.verified,
      'links', m.links
    )
    order by m.member_id
  ), '[]'::jsonb)
  into v_players
  from quiz_private.room_members m
  where m.room_code = p_code;

  v_res := jsonb_build_object(
    'type', 'state',
    'title', v_r.title,
    'phase', v_r.phase,
    'round', v_r.round_idx,
    'total', jsonb_array_length(v_r.questions),
    'epoch', v_r.epoch,
    'players', v_players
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
    if v_r.phase = 'reveal' then
      v_res := v_res || jsonb_build_object('key', (v_q->>'key')::int);
    end if;
  end if;
  return v_res;
end;
$$;

create function quiz_private.start_question(p_code text, p_round int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update quiz_private.room_members
  set current_answer = null
  where room_code = p_code;

  update quiz_private.rooms
  set phase = 'question',
      round_idx = p_round,
      question_deadline = now() + interval '15 seconds',
      reveal_until = null
  where code = p_code;
end;
$$;

create function quiz_private.finish_round(p_code text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_r quiz_private.rooms;
  v_key int;
begin
  select * into v_r from quiz_private.rooms where code = p_code for update;
  if not found or v_r.phase <> 'question' then
    return;
  end if;
  v_key := (v_r.questions->v_r.round_idx->>'key')::int;
  update quiz_private.room_members
  set score = score + case when current_answer = v_key then 100 else 0 end
  where room_code = p_code;

  update quiz_private.rooms
  set phase = 'reveal',
      question_deadline = null,
      reveal_until = now() + interval '3 seconds'
  where code = p_code;
end;
$$;

create function quiz_private.on_room_member_deleted()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_r quiz_private.rooms;
  v_cnt int;
  v_state jsonb;
begin
  select * into v_r
  from quiz_private.rooms
  where code = old.room_code
  for update;
  if not found then
    return null;
  end if;
  select count(*) into v_cnt
  from quiz_private.room_members
  where room_code = old.room_code;
  if v_cnt = 0 then
    delete from quiz_private.rooms where code = old.room_code;
    return null;
  end if;
  update quiz_private.room_members
  set verified = false
  where room_code = old.room_code;
  if v_cnt < 2 and v_r.phase in ('question', 'reveal') then
    update quiz_private.rooms
    set phase = 'aborted',
        epoch = epoch + 1,
        question_deadline = null,
        reveal_until = null
    where code = old.room_code;
  else
    update quiz_private.rooms
    set epoch = epoch + 1
    where code = old.room_code;
  end if;
  v_state := quiz_private.room_payload(old.room_code);
  if v_state is not null then
    perform realtime.send(v_state, 'room_state', 'room:' || old.room_code, true);
  end if;
  return null;
end;
$$;

create trigger trg_room_members_deleted
after delete on quiz_private.room_members
for each row execute function quiz_private.on_room_member_deleted();

-- Authenticated serverless DM RPCs (identity derived strictly from auth.uid())
create function public.quiz_dm_sync(device text)
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
begin
  return query select * from public.quiz_sync(v_player, device);
end;
$$;

create function public.quiz_dm_deliver(packet jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_id text;
  v_from text;
  v_to text;
  v_op text;
  v_box text;
  v_sig text;
  v_time bigint;
  v_res jsonb;
begin
  if packet is null or jsonb_typeof(packet) <> 'object' then
    return null;
  end if;
  if (select count(*) from jsonb_object_keys(packet)) <> 7 then
    return null;
  end if;
  v_id := packet->>'id';
  v_from := packet->>'from';
  v_to := packet->>'to';
  v_op := packet->>'op';
  v_box := packet->>'box';
  v_sig := packet->>'sig';
  if v_id is null or v_from is null or v_to is null or v_op is null
     or v_box is null or v_sig is null or (packet->>'time') is null then
    return null;
  end if;
  if v_id !~ '^[a-f0-9]{32}$'
     or v_from !~ '^[a-zA-Z0-9_-]{86}$'
     or v_to !~ '^[a-zA-Z0-9_-]{86}$'
     or v_from = v_to
     or v_op not in ('send', 'undo', 'delivered', 'read')
     or jsonb_typeof(packet->'time') <> 'number'
     or (packet->>'time') !~ '^[0-9]{1,16}$'
     or jsonb_typeof(packet->'box') <> 'string'
     or length(v_sig) <> 88
     or v_sig !~ '^[A-Za-z0-9+/]{86}==$'
     or length(v_box) > 6000
     or ((v_op in ('send', 'undo')) <> (v_box <> '')) then
    return null;
  end if;
  v_time := (packet->>'time')::bigint;
  if v_time <= 0 then
    return null;
  end if;
  v_res := public.quiz_deliver(v_player, packet);
  if v_res is not null then
    perform realtime.send(v_res, 'dm_event', 'dm:' || v_to, true);
    perform realtime.send(v_res, 'dm_event', 'dm:' || v_from, true);
  end if;
  return v_res;
end;
$$;

-- Authenticated serverless live-room RPCs
create function public.quiz_room_create(
  p_title text,
  p_party boolean,
  p_questions jsonb,
  p_name text,
  p_key text,
  p_links jsonb default '{}'::jsonb,
  p_link_consent text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_title text := btrim(coalesce(p_title, ''));
  v_name text := btrim(coalesce(p_name, ''));
  v_questions jsonb;
  v_links jsonb;
  v_code text;
  v_member_id text := replace(gen_random_uuid()::text, '-', '');
  v_alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_i int;
  v_idx int;
begin
  delete from quiz_private.rooms where expires <= now();
  delete from quiz_private.room_link_consents where created_at < now() - interval '7 days';

  if (select count(*) from quiz_private.rooms where host_player = v_player) >= 10 then
    raise exception 'room limit';
  end if;
  if length(v_title) not between 1 and 150 or length(v_name) not between 1 and 40 then
    raise exception 'invalid request';
  end if;
  if coalesce(p_key, '') !~ '^[A-Za-z0-9+/]{43}=$' then
    raise exception 'invalid key';
  end if;

  v_questions := quiz_private.validate_room_questions(p_questions);
  v_links := quiz_private.validate_room_links(p_links, p_link_consent);

  loop
    v_code := '';
    for v_i in 1..6 loop
      v_idx := 1 + floor(random() * length(v_alphabet))::int;
      if v_idx > length(v_alphabet) then
        v_idx := length(v_alphabet);
      end if;
      v_code := v_code || substr(v_alphabet, v_idx, 1);
    end loop;
    exit when not exists (select 1 from quiz_private.rooms where code = v_code);
  end loop;

  insert into quiz_private.rooms(code, host_player, title, limit_players, phase, round_idx, questions, epoch, expires)
  values (
    v_code,
    v_player,
    v_title,
    case when p_party then 12 else 2 end,
    'lobby',
    0,
    v_questions,
    1,
    now() + interval '2 hours'
  );

  insert into quiz_private.room_members(room_code, member_id, player, name, chat_key, links)
  values (v_code, v_member_id, v_player, v_name, p_key, v_links);

  if v_links <> '{}'::jsonb then
    insert into quiz_private.room_link_consents(player, member_id, version, networks, withdrawal)
    values (v_player, v_member_id, p_link_consent, array(select jsonb_object_keys(v_links)), false);
  end if;

  return jsonb_build_object(
    'id', v_member_id,
    'code', v_code,
    'state', quiz_private.room_payload(v_code)
  );
end;
$$;

create function public.quiz_room_join(
  p_code text,
  p_name text,
  p_key text,
  p_links jsonb default '{}'::jsonb,
  p_link_consent text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_name text := btrim(coalesce(p_name, ''));
  v_links jsonb;
  v_r quiz_private.rooms;
  v_cnt int;
  v_member_id text := replace(gen_random_uuid()::text, '-', '');
  v_state jsonb;
begin
  delete from quiz_private.rooms where expires <= now();
  if v_code !~ '^[A-Z0-9]{6}$' or length(v_name) not between 1 and 40 then
    raise exception 'unavailable';
  end if;
  if coalesce(p_key, '') !~ '^[A-Za-z0-9+/]{43}=$' then
    raise exception 'invalid key';
  end if;
  v_links := quiz_private.validate_room_links(p_links, p_link_consent);

  select * into v_r from quiz_private.rooms where code = v_code for update;
  if not found or v_r.phase <> 'lobby' or v_r.expires <= now() then
    raise exception 'unavailable';
  end if;

  select count(*) into v_cnt from quiz_private.room_members where room_code = v_code;
  if v_cnt >= v_r.limit_players then
    raise exception 'unavailable';
  end if;

  if exists (
    select 1 from quiz_private.room_members m
    where m.room_code = v_code
      and (
        m.player = v_player
        or m.chat_key = p_key
        or exists (
          select 1 from quiz_private.blocks b
          where (b.actor = v_player and b.target = m.player)
             or (b.actor = m.player and b.target = v_player)
        )
      )
  ) then
    raise exception 'unavailable';
  end if;

  update quiz_private.room_members set verified = false where room_code = v_code;
  update quiz_private.rooms set epoch = epoch + 1 where code = v_code;

  insert into quiz_private.room_members(room_code, member_id, player, name, chat_key, links)
  values (v_code, v_member_id, v_player, v_name, p_key, v_links);

  if v_links <> '{}'::jsonb then
    insert into quiz_private.room_link_consents(player, member_id, version, networks, withdrawal)
    values (v_player, v_member_id, p_link_consent, array(select jsonb_object_keys(v_links)), false);
  end if;

  v_state := quiz_private.room_payload(v_code);
  perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
  return jsonb_build_object('id', v_member_id, 'code', v_code, 'state', v_state);
end;
$$;

create function public.quiz_room_sync(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_r quiz_private.rooms;
  v_changed boolean := false;
  v_state jsonb;
begin
  select * into v_r from quiz_private.rooms where code = v_code and expires > now() for update;
  if not found then
    raise exception 'unavailable';
  end if;
  update quiz_private.room_members
  set last_seen = now()
  where room_code = v_code and player = v_player;
  if not found then
    raise exception 'unavailable';
  end if;

  if v_r.phase = 'question' and v_r.question_deadline is not null and now() >= v_r.question_deadline then
    perform quiz_private.finish_round(v_code);
    v_changed := true;
  elsif v_r.phase = 'reveal' and v_r.reveal_until is not null and now() >= v_r.reveal_until then
    if v_r.round_idx + 1 < jsonb_array_length(v_r.questions) then
      perform quiz_private.start_question(v_code, v_r.round_idx + 1);
    else
      update quiz_private.rooms
      set phase = 'finished', question_deadline = null, reveal_until = null
      where code = v_code;
    end if;
    v_changed := true;
  end if;

  v_state := quiz_private.room_payload(v_code);
  if v_changed then
    perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
  end if;
  return v_state;
end;
$$;

create function public.quiz_room_ready(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_r quiz_private.rooms;
  v_ready boolean;
  v_state jsonb;
begin
  select * into v_r from quiz_private.rooms where code = v_code and expires > now() for update;
  if not found then
    raise exception 'unavailable';
  end if;
  select ready into v_ready from quiz_private.room_members where room_code = v_code and player = v_player for update;
  if not found then
    raise exception 'unavailable';
  end if;
  if v_r.phase <> 'lobby' then
    return quiz_private.room_payload(v_code);
  end if;

  update quiz_private.room_members
  set ready = not v_ready, last_seen = now()
  where room_code = v_code and player = v_player;

  if (select count(*) from quiz_private.room_members where room_code = v_code) >= 2
     and not exists (select 1 from quiz_private.room_members where room_code = v_code and not ready) then
    perform quiz_private.start_question(v_code, 0);
  end if;

  v_state := quiz_private.room_payload(v_code);
  perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
  return v_state;
end;
$$;

create function public.quiz_room_answer(p_code text, p_round int, p_choice int)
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

    if found and not exists (
      select 1 from quiz_private.room_members where room_code = v_code and current_answer is null
    ) then
      perform quiz_private.finish_round(v_code);
    end if;
  end if;

  v_state := quiz_private.room_payload(v_code);
  perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
  return v_state;
end;
$$;

create function public.quiz_room_advance(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.quiz_room_sync(p_code);
end;
$$;

create function public.quiz_room_verify(p_code text, p_epoch int)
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
  if v_r.epoch = p_epoch
     and (select count(*) from quiz_private.room_members where room_code = v_code) > 1 then
    update quiz_private.room_members
    set verified = true, last_seen = now()
    where room_code = v_code and player = v_player and not verified;
    if found then
      v_state := quiz_private.room_payload(v_code);
      perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
      return v_state;
    end if;
  end if;
  return quiz_private.room_payload(v_code);
end;
$$;

create function public.quiz_room_mute(p_code text, p_target_id text, p_mute boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_me quiz_private.room_members;
begin
  select * into v_me from quiz_private.room_members where room_code = v_code and player = v_player for update;
  if not found or p_target_id is null or p_target_id = v_me.member_id then
    return;
  end if;
  if not exists (select 1 from quiz_private.room_members where room_code = v_code and member_id = p_target_id) then
    return;
  end if;
  if coalesce(p_mute, false) then
    update quiz_private.room_members
    set muted_ids = array(select distinct unnest(array_append(muted_ids, p_target_id)))
    where room_code = v_code and player = v_player;
  else
    update quiz_private.room_members
    set muted_ids = array_remove(muted_ids, p_target_id)
    where room_code = v_code and player = v_player;
  end if;
end;
$$;

create function public.quiz_room_unshare(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_me quiz_private.room_members;
  v_state jsonb;
begin
  perform 1 from quiz_private.rooms where code = v_code and expires > now() for update;
  if not found then
    raise exception 'unavailable';
  end if;
  select * into v_me from quiz_private.room_members where room_code = v_code and player = v_player for update;
  if not found then
    raise exception 'unavailable';
  end if;
  if v_me.links <> '{}'::jsonb then
    insert into quiz_private.room_link_consents(player, member_id, version, networks, withdrawal)
    values (v_player, v_me.member_id, 'social-room-v1', array(select jsonb_object_keys(v_me.links)), true);
    update quiz_private.room_members
    set links = '{}'::jsonb, last_seen = now()
    where room_code = v_code and player = v_player;
  end if;
  v_state := quiz_private.room_payload(v_code);
  perform realtime.send(v_state, 'room_state', 'room:' || v_code, true);
  return v_state;
end;
$$;

create function public.quiz_room_chat(
  p_code text,
  p_epoch int,
  p_seq int,
  p_boxes jsonb,
  p_to text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_r quiz_private.rooms;
  v_me quiz_private.room_members;
  v_peer quiz_private.room_members;
  v_targets_cnt int;
  v_box text;
begin
  select * into v_r from quiz_private.rooms where code = v_code and expires > now() for update;
  if not found then
    return jsonb_build_object('type', 'blocked');
  end if;
  select * into v_me from quiz_private.room_members where room_code = v_code and player = v_player for update;
  if not found
     or not v_me.verified
     or v_r.epoch <> p_epoch
     or p_boxes is null
     or jsonb_typeof(p_boxes) <> 'object'
     or p_seq is null
     or p_seq <= v_me.last_seq
     or (v_me.last_chat_at is not null and now() - v_me.last_chat_at < interval '2 seconds') then
    return jsonb_build_object('type', 'blocked');
  end if;

  select count(*) into v_targets_cnt
  from quiz_private.room_members m
  where m.room_code = v_code
    and m.member_id <> v_me.member_id
    and (p_to is null or m.member_id = p_to);

  if v_targets_cnt = 0
     or v_targets_cnt <> (select count(*) from jsonb_object_keys(p_boxes))
     or exists (
       select 1 from quiz_private.room_members m
       where m.room_code = v_code
         and m.member_id <> v_me.member_id
         and (p_to is null or m.member_id = p_to)
         and (not m.verified or not (p_boxes ? m.member_id))
     ) then
    return jsonb_build_object('type', 'unreachable');
  end if;

  if p_to is not null then
    select * into v_peer from quiz_private.room_members where room_code = v_code and member_id = p_to;
    if not found
       or v_me.member_id = any(v_peer.muted_ids)
       or p_to = any(v_me.muted_ids) then
      return jsonb_build_object('type', 'unreachable');
    end if;
  end if;

  for v_box in select value#>>'{}' from jsonb_each(p_boxes) loop
    if coalesce(length(v_box), 0) not between 40 and 2040
       or length(v_box) % 4 <> 0
       or v_box !~ '^[A-Za-z0-9+/]+={0,2}$' then
      return jsonb_build_object('type', 'blocked');
    end if;
  end loop;

  update quiz_private.room_members
  set last_seq = p_seq, last_chat_at = now(), last_seen = now()
  where room_code = v_code and player = v_player;

  for v_peer in
    select * from quiz_private.room_members m
    where m.room_code = v_code
      and m.member_id <> v_me.member_id
      and (p_to is null or m.member_id = p_to)
  loop
    if v_me.member_id = any(v_peer.muted_ids) then
      continue;
    end if;
    if exists (
      select 1 from quiz_private.blocks b
      where (b.actor = v_player and b.target = v_peer.player)
         or (b.actor = v_peer.player and b.target = v_player)
    ) then
      continue;
    end if;
    perform realtime.send(
      jsonb_build_object(
        'type', 'sealed',
        'id', v_me.member_id,
        'target', v_peer.member_id,
        'seq', p_seq,
        'epoch', p_epoch,
        'box', p_boxes->>v_peer.member_id
      ) || case when p_to is not null then jsonb_build_object('to', p_to) else '{}'::jsonb end,
      'room_chat',
      'room:' || v_code,
      true
    );
  end loop;

  return jsonb_build_object('type', 'accepted', 'seq', p_seq, 'epoch', p_epoch);
end;
$$;

create function public.quiz_room_leave(p_code text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_code, '')));
begin
  delete from quiz_private.room_members
  where room_code = v_code and player = v_player;
end;
$$;

revoke all on function
  quiz_private.require_player(boolean),
  quiz_private.validate_room_links(jsonb, text),
  quiz_private.validate_room_questions(jsonb),
  quiz_private.room_payload(text),
  quiz_private.start_question(text, int),
  quiz_private.finish_round(text),
  quiz_private.on_room_member_deleted()
from public, anon, authenticated;

revoke all on function quiz_realtime.can_access(text) from public, anon;
grant execute on function quiz_realtime.can_access(text) to authenticated;

revoke all on function
  public.quiz_dm_sync(text),
  public.quiz_dm_deliver(jsonb),
  public.quiz_room_create(text, boolean, jsonb, text, text, jsonb, text),
  public.quiz_room_join(text, text, text, jsonb, text),
  public.quiz_room_sync(text),
  public.quiz_room_ready(text),
  public.quiz_room_answer(text, int, int),
  public.quiz_room_advance(text),
  public.quiz_room_verify(text, int),
  public.quiz_room_mute(text, text, boolean),
  public.quiz_room_unshare(text),
  public.quiz_room_chat(text, int, int, jsonb, text),
  public.quiz_room_leave(text)
from public, anon;

grant execute on function
  public.quiz_dm_sync(text),
  public.quiz_dm_deliver(jsonb),
  public.quiz_room_create(text, boolean, jsonb, text, text, jsonb, text),
  public.quiz_room_join(text, text, text, jsonb, text),
  public.quiz_room_sync(text),
  public.quiz_room_ready(text),
  public.quiz_room_answer(text, int, int),
  public.quiz_room_advance(text),
  public.quiz_room_verify(text, int),
  public.quiz_room_mute(text, text, boolean),
  public.quiz_room_unshare(text),
  public.quiz_room_chat(text, int, int, jsonb, text),
  public.quiz_room_leave(text)
to authenticated;

commit;
