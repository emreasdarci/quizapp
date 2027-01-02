create or replace function public.quiz_room_quick_chat(
  p_code text,
  p_body text,
  p_is_reaction boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(false);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_clean text := btrim(coalesce(p_body, ''));
  v_m quiz_private.room_members;
  v_now timestamptz := now();
  v_message jsonb;
  v_peer record;
begin
  if length(v_clean) < 1 or length(v_clean) > 240 then
    raise exception 'invalid message';
  end if;
  select * into v_m
  from quiz_private.room_members
  where room_code = v_code and player = v_me
  for update;
  if not found then
    raise exception 'not in room';
  end if;
  if v_m.last_chat_at is not null and v_now - v_m.last_chat_at < interval '1 second' then
    raise exception 'slow down';
  end if;

  update quiz_private.room_members
  set last_chat_at = v_now, last_seen = v_now
  where room_code = v_code and member_id = v_m.member_id;

  v_message := jsonb_build_object(
    'type', case when p_is_reaction then 'reaction' else 'quick_chat' end,
    'id', v_m.member_id,
    'player', v_me,
    'name', v_m.name,
    'body', v_clean,
    'at', floor(extract(epoch from v_now) * 1000)
  );

  -- A room broadcast cannot exclude a blocked account. In mixed rooms,
  -- use the existing private user topics only for permitted recipients.
  if exists (
    select 1 from quiz_private.room_members m
    where m.room_code = v_code and quiz_private.is_blocked_pair(v_me, m.player)
  ) then
    for v_peer in
      select m.player, m.member_id from quiz_private.room_members m
      where m.room_code = v_code
        and not quiz_private.is_blocked_pair(v_me, m.player)
    loop
      perform realtime.send(
        v_message || jsonb_build_object('roomCode', v_code, 'target', v_peer.member_id),
        'social', 'user:' || v_peer.player::text, true
      );
    end loop;
  else
    perform realtime.send(v_message, 'room', 'room:' || v_code, true);
  end if;

  return jsonb_build_object('ok', true);
end;
$$;
