begin;

-- 1. Player public profiles (stored in quiz_private, accessed via verified RPCs)
create table if not exists quiz_private.player_profiles (
  player uuid primary key references quiz_private.players(player) on delete cascade,
  username text not null check (length(btrim(username)) between 2 and 40),
  avatar_asset text not null default 'assets/images/avatars/av_01.png'
    check (length(avatar_asset) between 1 and 120),
  league text not null default 'Başrol' check (length(league) between 1 and 40),
  total_points int not null default 0 check (total_points >= 0),
  matches_played int not null default 0 check (matches_played >= 0),
  wins int not null default 0 check (wins >= 0),
  favorite_show_ids text[] not null default '{}'::text[]
    check (coalesce(array_length(favorite_show_ids, 1), 0) <= 12),
  social_links jsonb not null default '{}'::jsonb
    check (jsonb_typeof(social_links) = 'object'),
  allow_random_invites boolean not null default true,
  last_active_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists player_profiles_username_idx
  on quiz_private.player_profiles (lower(username));
create index if not exists player_profiles_active_idx
  on quiz_private.player_profiles (last_active_at desc);
alter table quiz_private.player_profiles enable row level security;

-- 2. Follow graph
create table if not exists quiz_private.follows (
  follower uuid not null references quiz_private.players(player) on delete cascade,
  followee uuid not null references quiz_private.players(player) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower, followee),
  check (follower <> followee)
);
create index if not exists follows_followee_idx
  on quiz_private.follows (followee, created_at desc);
alter table quiz_private.follows enable row level security;

-- 3. Smart Direct Messaging (mutual follow = instant DM; otherwise 1 request msg until accepted)
create table if not exists quiz_private.direct_threads (
  id uuid primary key default gen_random_uuid(),
  player_a uuid not null references quiz_private.players(player) on delete cascade,
  player_b uuid not null references quiz_private.players(player) on delete cascade,
  requester uuid not null references quiz_private.players(player) on delete cascade,
  status text not null check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (player_a, player_b),
  check (player_a < player_b)
);
create index if not exists direct_threads_a_idx
  on quiz_private.direct_threads (player_a, updated_at desc);
create index if not exists direct_threads_b_idx
  on quiz_private.direct_threads (player_b, updated_at desc);
alter table quiz_private.direct_threads enable row level security;

create table if not exists quiz_private.direct_messages (
  id bigint generated always as identity primary key,
  thread_id uuid not null references quiz_private.direct_threads(id) on delete cascade,
  sender uuid not null references quiz_private.players(player) on delete cascade,
  body text not null check (length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists direct_messages_thread_idx
  on quiz_private.direct_messages (thread_id, id desc);
create index if not exists direct_messages_sender_rate_idx
  on quiz_private.direct_messages (sender, created_at desc);
alter table quiz_private.direct_messages enable row level security;

-- 4. Public matchmaking metadata on rooms & match invites
alter table quiz_private.rooms
  add column if not exists pool_key text,
  add column if not exists is_public_match boolean not null default false;

create index if not exists rooms_public_lobby_idx
  on quiz_private.rooms (pool_key, created_at desc)
  where is_public_match and phase = 'lobby';

create table if not exists quiz_private.match_invites (
  id uuid primary key default gen_random_uuid(),
  sender uuid not null references quiz_private.players(player) on delete cascade,
  target uuid not null references quiz_private.players(player) on delete cascade,
  room_code text not null references quiz_private.rooms(code) on delete cascade,
  pool_key text not null check (length(btrim(pool_key)) between 1 and 80),
  title text not null check (length(btrim(title)) between 1 and 150),
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'expired', 'cancelled')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '15 seconds'),
  check (sender <> target)
);
create index if not exists match_invites_target_idx
  on quiz_private.match_invites (target, created_at desc);
create index if not exists match_invites_sender_idx
  on quiz_private.match_invites (sender, created_at desc);
alter table quiz_private.match_invites enable row level security;

-- 5. Extend Realtime topic authorization to allow user:<player> and lobby:online
create or replace function quiz_realtime.can_access(p_topic text)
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
  if p_topic = 'lobby:online' then
    return true;
  elsif p_topic like 'user:%' then
    return substring(p_topic from 6) = v_player::text;
  elsif p_topic like 'dm:%' then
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

-- Allow authenticated clients to broadcast/track presence on lobby:online
drop policy if exists "quiz_realtime_lobby_insert" on realtime.messages;
create policy "quiz_realtime_lobby_insert"
on realtime.messages
for insert
to authenticated
with check (
  (select realtime.topic()) = 'lobby:online'
  and quiz_realtime.can_access('lobby:online')
);

-- Helper: check mutual follow
create or replace function quiz_private.is_mutual_follow(p_a uuid, p_b uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select exists (
    select 1 from quiz_private.follows where follower = p_a and followee = p_b
  ) and exists (
    select 1 from quiz_private.follows where follower = p_b and followee = p_a
  );
$$;

-- Helper: check block in either direction
create or replace function quiz_private.is_blocked_pair(p_a uuid, p_b uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select exists (
    select 1 from quiz_private.blocks
    where (actor = p_a and target = p_b)
       or (actor = p_b and target = p_a)
  );
$$;

-- 6. Profile RPCs
create or replace function public.quiz_profile_upsert(
  p_username text,
  p_avatar_asset text default 'assets/images/avatars/av_01.png',
  p_league text default 'Başrol',
  p_total_points int default 0,
  p_matches_played int default 0,
  p_wins int default 0,
  p_favorite_show_ids text[] default '{}'::text[],
  p_social_links jsonb default '{}'::jsonb,
  p_allow_random_invites boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player uuid := quiz_private.require_player(false);
  v_name text := btrim(coalesce(p_username, ''));
  v_links jsonb := '{}'::jsonb;
  v_k text;
  v_val jsonb;
  v_s text;
begin
  if length(v_name) < 2 or length(v_name) > 40 then
    raise exception 'invalid username';
  end if;
  if p_social_links is not null and jsonb_typeof(p_social_links) = 'object' then
    for v_k, v_val in select key, value from jsonb_each(p_social_links) loop
      if v_k in ('Instagram', 'TikTok', 'X', 'YouTube', 'Letterboxd', 'Twitch')
         and jsonb_typeof(v_val) = 'string' then
        v_s := regexp_replace(btrim(v_val#>>'{}'), '^@', '');
        if length(v_s) between 1 and 40 and v_s ~ '^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,39}$' then
          v_links := v_links || jsonb_build_object(v_k, v_s);
        end if;
      end if;
    end loop;
  end if;

  insert into quiz_private.player_profiles(
    player, username, avatar_asset, league, total_points, matches_played, wins,
    favorite_show_ids, social_links, allow_random_invites, last_active_at, updated_at
  )
  values (
    v_player,
    v_name,
    coalesce(nullif(btrim(p_avatar_asset), ''), 'assets/images/avatars/av_01.png'),
    coalesce(nullif(btrim(p_league), ''), 'Başrol'),
    greatest(0, coalesce(p_total_points, 0)),
    greatest(0, coalesce(p_matches_played, 0)),
    greatest(0, coalesce(p_wins, 0)),
    coalesce(p_favorite_show_ids[1:8], '{}'::text[]),
    v_links,
    coalesce(p_allow_random_invites, true),
    now(),
    now()
  )
  on conflict (player) do update
  set username = excluded.username,
      avatar_asset = excluded.avatar_asset,
      league = excluded.league,
      total_points = excluded.total_points,
      matches_played = excluded.matches_played,
      wins = excluded.wins,
      favorite_show_ids = excluded.favorite_show_ids,
      social_links = excluded.social_links,
      allow_random_invites = excluded.allow_random_invites,
      last_active_at = now(),
      updated_at = now();

  return jsonb_build_object(
    'player', v_player,
    'followers', (select count(*) from quiz_private.follows where followee = v_player),
    'following', (select count(*) from quiz_private.follows where follower = v_player)
  );
end;
$$;

create or replace function public.quiz_profile_get(p_target uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(false);
  v_prof quiz_private.player_profiles;
  v_i_follow boolean;
  v_follows_me boolean;
  v_blocked boolean;
  v_a uuid;
  v_b uuid;
  v_thread quiz_private.direct_threads;
  v_my_sent int := 0;
  v_dm_status text := 'none';
begin
  if p_target is null then
    raise exception 'invalid target';
  end if;
  v_blocked := quiz_private.is_blocked_pair(v_me, p_target);
  select * into v_prof from quiz_private.player_profiles where player = p_target;
  if not found then
    return jsonb_build_object(
      'player', p_target,
      'username', 'Oyuncu',
      'avatarAsset', 'assets/images/avatars/av_01.png',
      'league', 'Başrol',
      'totalPoints', 0,
      'matchesPlayed', 0,
      'wins', 0,
      'favoriteShowIds', '[]'::jsonb,
      'socialLinks', '{}'::jsonb,
      'allowRandomInvites', true,
      'followers', (select count(*) from quiz_private.follows where followee = p_target),
      'following', (select count(*) from quiz_private.follows where follower = p_target),
      'iFollow', exists(select 1 from quiz_private.follows where follower = v_me and followee = p_target),
      'followsMe', exists(select 1 from quiz_private.follows where follower = p_target and followee = v_me),
      'isMutual', quiz_private.is_mutual_follow(v_me, p_target),
      'isBlocked', v_blocked,
      'isSelf', v_me = p_target,
      'dmStatus', case when quiz_private.is_mutual_follow(v_me, p_target) then 'mutual' else 'none' end,
      'threadId', null
    );
  end if;

  v_i_follow := exists(select 1 from quiz_private.follows where follower = v_me and followee = p_target);
  v_follows_me := exists(select 1 from quiz_private.follows where follower = p_target and followee = v_me);

  if v_me <> p_target then
    v_a := least(v_me, p_target);
    v_b := greatest(v_me, p_target);
    select * into v_thread
    from quiz_private.direct_threads
    where player_a = v_a and player_b = v_b;
    if found then
      if v_i_follow and v_follows_me then
        v_dm_status := 'mutual';
      elsif v_thread.status = 'accepted' then
        v_dm_status := 'accepted';
      elsif v_thread.status = 'declined' then
        v_dm_status := case when v_thread.requester = v_me then 'declined_out' else 'declined_in' end;
      else
        select count(*) into v_my_sent
        from quiz_private.direct_messages
        where thread_id = v_thread.id and sender = v_me;
        v_dm_status := case when v_thread.requester = v_me then 'pending_out' else 'pending_in' end;
      end if;
    elsif v_i_follow and v_follows_me then
      v_dm_status := 'mutual';
    end if;
  end if;

  return jsonb_build_object(
    'player', v_prof.player,
    'username', v_prof.username,
    'avatarAsset', v_prof.avatar_asset,
    'league', v_prof.league,
    'totalPoints', v_prof.total_points,
    'matchesPlayed', v_prof.matches_played,
    'wins', v_prof.wins,
    'favoriteShowIds', to_jsonb(v_prof.favorite_show_ids),
    'socialLinks', v_prof.social_links,
    'allowRandomInvites', v_prof.allow_random_invites,
    'lastActiveAt', v_prof.last_active_at,
    'followers', (select count(*) from quiz_private.follows where followee = p_target),
    'following', (select count(*) from quiz_private.follows where follower = p_target),
    'iFollow', v_i_follow,
    'followsMe', v_follows_me,
    'isMutual', v_i_follow and v_follows_me,
    'isBlocked', v_blocked,
    'isSelf', v_me = p_target,
    'dmStatus', v_dm_status,
    'myPendingCount', v_my_sent,
    'threadId', v_thread.id
  );
end;
$$;

create or replace function public.quiz_players_search(
  p_query text default '',
  p_limit int default 30
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(false);
  v_q text := lower(btrim(coalesce(p_query, '')));
  v_lim int := least(greatest(coalesce(p_limit, 30), 1), 50);
  v_rows jsonb;
begin
  select coalesce(jsonb_agg(row_obj), '[]'::jsonb)
  into v_rows
  from (
    select jsonb_build_object(
      'player', pp.player,
      'username', pp.username,
      'avatarAsset', pp.avatar_asset,
      'league', pp.league,
      'totalPoints', pp.total_points,
      'favoriteShowIds', to_jsonb(pp.favorite_show_ids),
      'iFollow', exists(select 1 from quiz_private.follows f where f.follower = v_me and f.followee = pp.player),
      'followsMe', exists(select 1 from quiz_private.follows f where f.follower = pp.player and f.followee = v_me),
      'isMutual', quiz_private.is_mutual_follow(v_me, pp.player),
      'lastActiveAt', pp.last_active_at
    ) as row_obj
    from quiz_private.player_profiles pp
    join quiz_private.players pl on pl.player = pp.player and not pl.suspended
    where pp.player <> v_me
      and not quiz_private.is_blocked_pair(v_me, pp.player)
      and (v_q = '' or lower(pp.username) like '%' || v_q || '%')
    order by
      (exists(select 1 from quiz_private.follows f where f.follower = v_me and f.followee = pp.player)) desc,
      pp.last_active_at desc
    limit v_lim
  ) sub;
  return v_rows;
end;
$$;

-- 7. Follow toggle RPC
create or replace function public.quiz_follow_toggle(
  p_target uuid,
  p_follow boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(true);
  v_mutual boolean;
  v_a uuid;
  v_b uuid;
begin
  if p_target is null or p_target = v_me then
    raise exception 'invalid target';
  end if;
  if quiz_private.is_blocked_pair(v_me, p_target) then
    raise exception 'blocked';
  end if;
  if not exists (select 1 from quiz_private.players where player = p_target and not suspended) then
    raise exception 'not found';
  end if;

  if p_follow then
    insert into quiz_private.follows(follower, followee)
    values (v_me, p_target)
    on conflict do nothing;
  else
    delete from quiz_private.follows
    where follower = v_me and followee = p_target;
  end if;

  v_mutual := quiz_private.is_mutual_follow(v_me, p_target);

  -- Mutual follow automatically unlocks any pending DM request between them
  if v_mutual then
    v_a := least(v_me, p_target);
    v_b := greatest(v_me, p_target);
    update quiz_private.direct_threads
    set status = 'accepted', updated_at = now()
    where player_a = v_a and player_b = v_b and status <> 'accepted';
  end if;

  if p_follow then
    perform realtime.send(
      jsonb_build_object(
        'type', 'follow_update',
        'from', v_me,
        'isMutual', v_mutual
      ),
      'social',
      'user:' || p_target::text,
      true
    );
  end if;

  return jsonb_build_object(
    'iFollow', p_follow,
    'followsMe', exists(select 1 from quiz_private.follows where follower = p_target and followee = v_me),
    'isMutual', v_mutual,
    'followers', (select count(*) from quiz_private.follows where followee = p_target),
    'following', (select count(*) from quiz_private.follows where follower = p_target)
  );
end;
$$;

-- 8. Smart Direct Messaging RPCs
create or replace function public.quiz_direct_send(
  p_target uuid,
  p_body text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(true);
  v_clean text := btrim(coalesce(p_body, ''));
  v_a uuid;
  v_b uuid;
  v_mutual boolean;
  v_thread quiz_private.direct_threads;
  v_sent_count int;
  v_msg quiz_private.direct_messages;
  v_my_name text;
begin
  if p_target is null or p_target = v_me then
    raise exception 'invalid target';
  end if;
  if length(v_clean) < 1 or length(v_clean) > 1000 then
    raise exception 'invalid message';
  end if;
  if quiz_private.is_blocked_pair(v_me, p_target) then
    raise exception 'blocked';
  end if;
  if not exists (select 1 from quiz_private.players where player = p_target and not suspended) then
    raise exception 'not found';
  end if;
  if (select count(*) from quiz_private.direct_messages
      where sender = v_me and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'rate limit';
  end if;

  v_a := least(v_me, p_target);
  v_b := greatest(v_me, p_target);
  v_mutual := quiz_private.is_mutual_follow(v_me, p_target);

  select * into v_thread
  from quiz_private.direct_threads
  where player_a = v_a and player_b = v_b
  for update;

  if not found then
    insert into quiz_private.direct_threads(player_a, player_b, requester, status)
    values (v_a, v_b, v_me, case when v_mutual then 'accepted' else 'pending' end)
    returning * into v_thread;
  else
    if v_mutual and v_thread.status <> 'accepted' then
      update quiz_private.direct_threads
      set status = 'accepted', updated_at = now()
      where id = v_thread.id
      returning * into v_thread;
    elsif v_thread.status = 'pending' then
      if v_thread.requester = v_me then
        select count(*) into v_sent_count
        from quiz_private.direct_messages
        where thread_id = v_thread.id and sender = v_me;
        if v_sent_count >= 1 then
          raise exception 'request_pending';
        end if;
      else
        -- Recipient replying automatically accepts the request
        update quiz_private.direct_threads
        set status = 'accepted', updated_at = now()
        where id = v_thread.id
        returning * into v_thread;
      end if;
    elsif v_thread.status = 'declined' then
      if v_thread.requester = v_me then
        raise exception 'request_declined';
      else
        update quiz_private.direct_threads
        set status = 'accepted', updated_at = now()
        where id = v_thread.id
        returning * into v_thread;
      end if;
    end if;
  end if;

  insert into quiz_private.direct_messages(thread_id, sender, body)
  values (v_thread.id, v_me, v_clean)
  returning * into v_msg;

  update quiz_private.direct_threads
  set updated_at = now()
  where id = v_thread.id;

  select coalesce(username, 'Oyuncu') into v_my_name
  from quiz_private.player_profiles
  where player = v_me;

  perform realtime.send(
    jsonb_build_object(
      'type', 'dm_message',
      'threadId', v_thread.id,
      'status', v_thread.status,
      'sender', v_me,
      'senderName', coalesce(v_my_name, 'Oyuncu'),
      'message', jsonb_build_object(
        'id', v_msg.id,
        'sender', v_msg.sender,
        'body', v_msg.body,
        'createdAt', v_msg.created_at
      )
    ),
    'social',
    'user:' || p_target::text,
    true
  );

  return jsonb_build_object(
    'threadId', v_thread.id,
    'status', v_thread.status,
    'isMutual', v_mutual,
    'message', jsonb_build_object(
      'id', v_msg.id,
      'sender', v_msg.sender,
      'body', v_msg.body,
      'createdAt', v_msg.created_at
    )
  );
end;
$$;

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
  if v_thread.requester = v_me then
    raise exception 'cannot respond to own request';
  end if;

  update quiz_private.direct_threads
  set status = case when p_accept then 'accepted' else 'declined' end,
      updated_at = now()
  where id = v_thread.id
  returning * into v_thread;

  v_other := case when v_thread.player_a = v_me then v_thread.player_b else v_thread.player_a end;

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

create or replace function public.quiz_direct_inbox()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(false);
  v_rows jsonb;
begin
  select coalesce(jsonb_agg(item order by updated_at desc), '[]'::jsonb)
  into v_rows
  from (
    select
      t.updated_at,
      jsonb_build_object(
        'threadId', t.id,
        'peerPlayer', case when t.player_a = v_me then t.player_b else t.player_a end,
        'peerName', coalesce(pp.username, 'Oyuncu'),
        'peerAvatar', coalesce(pp.avatar_asset, 'assets/images/avatars/av_01.png'),
        'peerLeague', coalesce(pp.league, 'Başrol'),
        'status', case
          when quiz_private.is_mutual_follow(v_me, case when t.player_a = v_me then t.player_b else t.player_a end)
            then 'accepted'
          else t.status
        end,
        'requester', t.requester,
        'isIncomingRequest', (t.status = 'pending' and t.requester <> v_me and not quiz_private.is_mutual_follow(v_me, case when t.player_a = v_me then t.player_b else t.player_a end)),
        'isOutgoingRequest', (t.status = 'pending' and t.requester = v_me and not quiz_private.is_mutual_follow(v_me, case when t.player_a = v_me then t.player_b else t.player_a end)),
        'isMutual', quiz_private.is_mutual_follow(v_me, case when t.player_a = v_me then t.player_b else t.player_a end),
        'lastBody', lm.body,
        'lastSender', lm.sender,
        'lastAt', coalesce(lm.created_at, t.updated_at),
        'unreadCount', (
          select count(*) from quiz_private.direct_messages um
          where um.thread_id = t.id and um.sender <> v_me and um.read_at is null
        )
      ) as item
    from quiz_private.direct_threads t
    left join quiz_private.player_profiles pp
      on pp.player = case when t.player_a = v_me then t.player_b else t.player_a end
    left join lateral (
      select body, sender, created_at
      from quiz_private.direct_messages m
      where m.thread_id = t.id
      order by m.id desc
      limit 1
    ) lm on true
    where (t.player_a = v_me or t.player_b = v_me)
      and not quiz_private.is_blocked_pair(v_me, case when t.player_a = v_me then t.player_b else t.player_a end)
  ) sub;
  return v_rows;
end;
$$;

create or replace function public.quiz_direct_messages(
  p_thread_id uuid,
  p_limit int default 80
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(false);
  v_thread quiz_private.direct_threads;
  v_other uuid;
  v_mutual boolean;
  v_msgs jsonb;
  v_my_count int;
begin
  select * into v_thread
  from quiz_private.direct_threads
  where id = p_thread_id
    and (player_a = v_me or player_b = v_me);
  if not found then
    raise exception 'not found';
  end if;
  v_other := case when v_thread.player_a = v_me then v_thread.player_b else v_thread.player_a end;
  if quiz_private.is_blocked_pair(v_me, v_other) then
    raise exception 'blocked';
  end if;
  v_mutual := quiz_private.is_mutual_follow(v_me, v_other);

  update quiz_private.direct_messages
  set read_at = now()
  where thread_id = v_thread.id and sender <> v_me and read_at is null;

  select count(*) into v_my_count
  from quiz_private.direct_messages
  where thread_id = v_thread.id and sender = v_me;

  select coalesce(jsonb_agg(msg order by id asc), '[]'::jsonb)
  into v_msgs
  from (
    select
      m.id,
      jsonb_build_object(
        'id', m.id,
        'sender', m.sender,
        'isMine', m.sender = v_me,
        'body', m.body,
        'createdAt', m.created_at,
        'readAt', m.read_at
      ) as msg
    from quiz_private.direct_messages m
    where m.thread_id = v_thread.id
    order by m.id desc
    limit least(greatest(coalesce(p_limit, 80), 1), 200)
  ) sub;

  return jsonb_build_object(
    'threadId', v_thread.id,
    'peerPlayer', v_other,
    'status', case when v_mutual then 'accepted' else v_thread.status end,
    'requester', v_thread.requester,
    'isMutual', v_mutual,
    'canSend', (
      v_mutual
      or v_thread.status = 'accepted'
      or (v_thread.status = 'pending' and v_thread.requester <> v_me)
      or (v_thread.status = 'pending' and v_thread.requester = v_me and v_my_count < 1)
    ),
    'messages', v_msgs
  );
end;
$$;

-- 9. Public matchmaking & direct duel invite RPCs
create or replace function public.quiz_match_find_or_open(
  p_pool_key text,
  p_title text,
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
  v_me uuid := quiz_private.require_player(true);
  v_pool text := btrim(coalesce(p_pool_key, ''));
  v_existing_code text;
  v_res jsonb;
begin
  if length(v_pool) < 1 or length(v_pool) > 80 then
    raise exception 'invalid pool';
  end if;

  -- Try joining an existing open public 1v1 lobby for the exact same show/category
  select r.code into v_existing_code
  from quiz_private.rooms r
  where r.is_public_match = true
    and r.pool_key = v_pool
    and r.phase = 'lobby'
    and r.limit_players = 2
    and r.expires > now()
    and r.created_at > now() - interval '90 seconds'
    and (select count(*) from quiz_private.room_members rm where rm.room_code = r.code) = 1
    and not exists (
      select 1 from quiz_private.room_members rm
      where rm.room_code = r.code
        and (rm.player = v_me or quiz_private.is_blocked_pair(v_me, rm.player))
    )
  order by r.created_at asc
  limit 1
  for update skip locked;

  if v_existing_code is not null then
    v_res := public.quiz_room_join(v_existing_code, p_name, p_key, p_links, p_link_consent);
    return v_res || jsonb_build_object('matched', true);
  end if;

  v_res := public.quiz_room_create(p_title, false, p_questions, p_name, p_key, p_links, p_link_consent);
  update quiz_private.rooms
  set pool_key = v_pool, is_public_match = true
  where code = v_res->>'code';
  return v_res || jsonb_build_object('matched', false);
end;
$$;

create or replace function public.quiz_match_invite_send(
  p_target uuid,
  p_room_code text,
  p_pool_key text,
  p_title text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(true);
  v_code text := upper(btrim(coalesce(p_room_code, '')));
  v_allow boolean := true;
  v_mutual boolean := false;
  v_sender_name text;
  v_sender_avatar text;
  v_inv quiz_private.match_invites;
begin
  if p_target is null or p_target = v_me then
    raise exception 'invalid target';
  end if;
  if quiz_private.is_blocked_pair(v_me, p_target) then
    raise exception 'blocked';
  end if;
  if not exists (
    select 1 from quiz_private.room_members rm
    join quiz_private.rooms r on r.code = rm.room_code
    where rm.room_code = v_code and rm.player = v_me and r.phase = 'lobby' and r.expires > now()
  ) then
    raise exception 'room unavailable';
  end if;

  v_mutual := quiz_private.is_mutual_follow(v_me, p_target);
  select coalesce(allow_random_invites, true) into v_allow
  from quiz_private.player_profiles
  where player = p_target;
  if not coalesce(v_allow, true) and not v_mutual then
    raise exception 'invites_disabled';
  end if;

  -- Spam cooldown: do not re-invite someone who declined in the last 60 seconds
  if exists (
    select 1 from quiz_private.match_invites
    where target = p_target
      and status in ('declined', 'pending')
      and created_at > now() - interval '60 seconds'
      and (sender = v_me or not v_mutual)
  ) then
    raise exception 'cooldown';
  end if;

  insert into quiz_private.match_invites(sender, target, room_code, pool_key, title)
  values (v_me, p_target, v_code, btrim(p_pool_key), btrim(p_title))
  returning * into v_inv;

  select coalesce(username, 'Oyuncu'), coalesce(avatar_asset, 'assets/images/avatars/av_01.png')
  into v_sender_name, v_sender_avatar
  from quiz_private.player_profiles
  where player = v_me;

  perform realtime.send(
    jsonb_build_object(
      'type', 'match_invite',
      'inviteId', v_inv.id,
      'roomCode', v_inv.room_code,
      'poolKey', v_inv.pool_key,
      'title', v_inv.title,
      'sender', v_me,
      'senderName', coalesce(v_sender_name, 'Oyuncu'),
      'senderAvatar', coalesce(v_sender_avatar, 'assets/images/avatars/av_01.png'),
      'expiresAt', v_inv.expires_at
    ),
    'social',
    'user:' || p_target::text,
    true
  );

  return jsonb_build_object('inviteId', v_inv.id, 'expiresAt', v_inv.expires_at);
end;
$$;

create or replace function public.quiz_match_invite_respond(
  p_invite_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := quiz_private.require_player(true);
  v_inv quiz_private.match_invites;
begin
  select * into v_inv
  from quiz_private.match_invites
  where id = p_invite_id and target = v_me
  for update;
  if not found then
    raise exception 'not found';
  end if;
  if v_inv.status <> 'pending' or v_inv.expires_at < now() then
    update quiz_private.match_invites set status = 'expired' where id = v_inv.id and status = 'pending';
    raise exception 'expired';
  end if;

  update quiz_private.match_invites
  set status = case when p_accept then 'accepted' else 'declined' end
  where id = v_inv.id
  returning * into v_inv;

  perform realtime.send(
    jsonb_build_object(
      'type', 'match_invite_response',
      'inviteId', v_inv.id,
      'roomCode', v_inv.room_code,
      'accepted', p_accept,
      'by', v_me
    ),
    'social',
    'user:' || v_inv.sender::text,
    true
  );

  return jsonb_build_object(
    'inviteId', v_inv.id,
    'roomCode', v_inv.room_code,
    'status', v_inv.status
  );
end;
$$;

-- 10. Instant ephemeral in-match quick chat & reactions (no safety-code gate)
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

  perform realtime.send(
    jsonb_build_object(
      'type', case when p_is_reaction then 'reaction' else 'quick_chat' end,
      'id', v_m.member_id,
      'player', v_me,
      'name', v_m.name,
      'body', v_clean,
      'at', floor(extract(epoch from v_now) * 1000)
    ),
    'room',
    'room:' || v_code,
    true
  );

  return jsonb_build_object('ok', true);
end;
$$;

-- Grants
revoke all on function
  public.quiz_profile_upsert(text, text, text, int, int, int, text[], jsonb, boolean),
  public.quiz_profile_get(uuid),
  public.quiz_players_search(text, int),
  public.quiz_follow_toggle(uuid, boolean),
  public.quiz_direct_send(uuid, text),
  public.quiz_direct_respond(uuid, boolean),
  public.quiz_direct_inbox(),
  public.quiz_direct_messages(uuid, int),
  public.quiz_match_find_or_open(text, text, jsonb, text, text, jsonb, text),
  public.quiz_match_invite_send(uuid, text, text, text),
  public.quiz_match_invite_respond(uuid, boolean),
  public.quiz_room_quick_chat(text, text, boolean)
from public, anon;

grant execute on function
  public.quiz_profile_upsert(text, text, text, int, int, int, text[], jsonb, boolean),
  public.quiz_profile_get(uuid),
  public.quiz_players_search(text, int),
  public.quiz_follow_toggle(uuid, boolean),
  public.quiz_direct_send(uuid, text),
  public.quiz_direct_respond(uuid, boolean),
  public.quiz_direct_inbox(),
  public.quiz_direct_messages(uuid, int),
  public.quiz_match_find_or_open(text, text, jsonb, text, text, jsonb, text),
  public.quiz_match_invite_send(uuid, text, text, text),
  public.quiz_match_invite_respond(uuid, boolean),
  public.quiz_room_quick_chat(text, text, boolean)
to authenticated;

commit;
