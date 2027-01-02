begin;

-- Verified partner organizations who can author custom event questions regardless of RP level.
-- Players can NEVER self-grant is_partner; only DB admins / service_role may update these columns.
alter table quiz_private.player_profiles
  add column if not exists is_partner boolean not null default false,
  add column if not exists partner_name text;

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
  v_is_partner boolean := false;
  v_partner_name text;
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
      updated_at = now()
  returning is_partner, partner_name into v_is_partner, v_partner_name;

  return jsonb_build_object(
    'player', v_player,
    'isPartner', coalesce(v_is_partner, false),
    'partnerName', v_partner_name,
    'followers', (select count(*) from quiz_private.follows where followee = v_player),
    'following', (select count(*) from quiz_private.follows where follower = v_player)
  );
end;
$$;

commit;
