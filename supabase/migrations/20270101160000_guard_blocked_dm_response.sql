-- Blocked pairs cannot accept or reject a stale message request.
create or replace function public.quiz_direct_respond(
  p_thread_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(true);
  v_thread quiz_private.direct_threads;
  v_other uuid;
begin
  select * into v_thread
  from quiz_private.direct_threads
  where id = p_thread_id
    and (player_a = v_me or player_b = v_me)
  for update;
  if not found then
    raise exception 'not found';
  end if;
  v_other := case when v_thread.player_a = v_me then v_thread.player_b else v_thread.player_a end;
  if quiz_private.is_blocked_pair(v_me, v_other) then
    raise exception 'blocked';
  end if;
  if v_thread.requester = v_me then
    raise exception 'cannot respond to own request';
  end if;

  update quiz_private.direct_threads
  set status = case when p_accept then 'accepted' else 'declined' end,
      updated_at = now()
  where id = v_thread.id
  returning * into v_thread;


  perform realtime.send(
    jsonb_build_object(
      'type', 'dm_status',
      'threadId', v_thread.id,
      'status', v_thread.status,
      'from', v_me
    ),
    'social',
    'user:' || v_other::text,
    true
  );

  return jsonb_build_object(
    'threadId', v_thread.id,
    'status', v_thread.status
  );
end;
$$;
