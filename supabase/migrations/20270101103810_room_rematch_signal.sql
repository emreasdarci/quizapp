begin;

-- In-room rematch voting & shared show/category picker signal
create or replace function public.quiz_room_rematch_signal(
  p_code text,
  p_action text,
  p_pool_key text default null,
  p_title text default null,
  p_next_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(false);
  v_code text := upper(btrim(coalesce(p_code, '')));
  v_action text := lower(btrim(coalesce(p_action, '')));
  v_m quiz_private.room_members;
  v_pool text := nullif(btrim(coalesce(p_pool_key, '')), '');
  v_title text := nullif(btrim(coalesce(p_title, '')), '');
  v_next text := nullif(upper(btrim(coalesce(p_next_code, ''))), '');
begin
  if v_action not in ('want', 'pick', 'start', 'decline') then
    raise exception 'invalid action';
  end if;
  if v_pool is not null and length(v_pool) > 80 then
    raise exception 'invalid pool';
  end if;
  if v_title is not null and length(v_title) > 150 then
    raise exception 'invalid title';
  end if;
  if v_next is not null and v_next !~ '^[A-Z0-9]{6}$' then
    raise exception 'invalid next code';
  end if;

  select * into v_m
  from quiz_private.room_members
  where room_code = v_code and player = v_me;
  if not found then
    raise exception 'not in room';
  end if;

  perform realtime.send(
    jsonb_build_object(
      'type', 'rematch',
      'id', v_m.member_id,
      'player', v_me,
      'name', v_m.name,
      'action', v_action,
      'poolKey', v_pool,
      'title', v_title,
      'nextCode', v_next,
      'at', floor(extract(epoch from now()) * 1000)
    ),
    'room',
    'room:' || v_code,
    true
  );

  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.quiz_room_rematch_signal(text, text, text, text, text)
from public, anon;

grant execute on function public.quiz_room_rematch_signal(text, text, text, text, text)
to authenticated;

commit;
