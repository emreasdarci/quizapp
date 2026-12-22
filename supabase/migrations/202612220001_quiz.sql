begin;
create schema if not exists quiz_private;
revoke all on schema quiz_private from public, anon, authenticated;

create table quiz_private.players(
  owner uuid primary key references auth.users(id) on delete cascade,
  player uuid unique not null default gen_random_uuid(),
  suspended boolean not null default false
);
create table quiz_private.blocks(
  actor uuid references quiz_private.players(player) on delete cascade,
  target uuid references quiz_private.players(player) on delete cascade,
  primary key(actor,target), check(actor<>target)
);
create index block_target on quiz_private.blocks(target);
create table quiz_private.reports(
  id bigint generated always as identity primary key,
  actor uuid not null references quiz_private.players(player) on delete cascade,
  target uuid not null references quiz_private.players(player) on delete cascade,
  created_at timestamptz not null default now(),
  detail text not null check(length(detail) between 1 and 2000),
  resolved boolean not null default false, check(actor<>target)
);
create index report_rate on quiz_private.reports(actor,created_at);
alter table quiz_private.players enable row level security;
alter table quiz_private.blocks enable row level security;
alter table quiz_private.reports enable row level security;

create function public.quiz_enter() returns jsonb language plpgsql
security definer set search_path='' as $$
declare u uuid := auth.uid(); p uuid;
begin
  if not exists(select from auth.users where id=u and email_confirmed_at is not null
    and (banned_until is null or banned_until<now())) then raise exception 'unverified'; end if;
  insert into quiz_private.players(owner) values(u) on conflict do nothing;
  select player into strict p from quiz_private.players where owner=u and not suspended;
  return jsonb_build_object('id',u,'player',p,'blocked',array(
    select target from quiz_private.blocks where actor=p
    union select actor from quiz_private.blocks where target=p
  ));
end $$;

create function public.quiz_moderate(other uuid, evidence text default null)
returns void language plpgsql security definer set search_path='' as $$
declare p uuid;
begin
  select player into strict p from quiz_private.players where owner=auth.uid() and not suspended for update;
  if evidence is null then
    insert into quiz_private.blocks values(p,other) on conflict do nothing;
  else
    if (select count(*) from quiz_private.reports where actor=p and created_at>now()-interval '1 hour')>=20
    then raise exception 'report limit'; end if;
    insert into quiz_private.reports(actor,target,detail) values(p,other,evidence);
  end if;
end $$;

create function public.quiz_delete_me() returns void language plpgsql
security definer set search_path='' as $$
begin
  delete from auth.users where id=auth.uid();
  if not found then raise exception 'account unavailable'; end if;
end $$;

revoke all on function public.quiz_enter(), public.quiz_moderate(uuid,text), public.quiz_delete_me() from public,anon;
grant execute on function public.quiz_enter(), public.quiz_moderate(uuid,text), public.quiz_delete_me() to authenticated;
commit;
