begin;
create table quiz_private.devices(
  address text primary key check(address ~ '^[a-zA-Z0-9_-]{86}$'),
  player uuid not null references quiz_private.players(player) on delete cascade
);
create index devices_owner on quiz_private.devices(player);
create table quiz_private.letters(
  id text primary key check(id ~ '^[a-f0-9]{32}$'),
  sender text not null references quiz_private.devices(address) on delete cascade,
  recipient text not null references quiz_private.devices(address) on delete cascade,
  created timestamptz not null default now(),
  message jsonb not null, receipt jsonb,
  check(sender<>recipient)
);
create index sender_time on quiz_private.letters(sender,created desc);
create index recipient_time on quiz_private.letters(recipient,created desc);
alter table quiz_private.devices enable row level security;
alter table quiz_private.letters enable row level security;

-- Only the WSS relay may bind an address, after validating its signed challenge.
create function public.quiz_sync(who uuid,device text) returns setof jsonb
language plpgsql security definer set search_path='' as $$
begin
  perform from quiz_private.players where player=who and not suspended for update;
  if not found then raise exception 'unavailable'; end if;
  insert into quiz_private.devices(address,player) values(device,who) on conflict do nothing;
  if not exists(select from quiz_private.devices where address=device and player=who)
    or (select count(*) from quiz_private.devices where player=who)>12 then raise exception 'device'; end if;
  return query
    select jsonb_build_object('created',floor(extract(epoch from l.created)*1000),'message',l.message,'receipt',l.receipt)
    from quiz_private.letters l
    join quiz_private.devices d on d.address=case when l.sender=device then l.recipient else l.sender end
    where (l.sender=device or l.recipient=device)
    and not exists(select from quiz_private.blocks where (actor=who and target=d.player) or (actor=d.player and target=who))
    order by l.created desc limit 300;
end $$;

create function public.quiz_deliver(who uuid,packet jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  src text:=packet->>'from'; dst text:=packet->>'to'; op text:=packet->>'op';
  peer uuid; l quiz_private.letters;
begin
  perform from quiz_private.players where player=who and not suspended for update;
  if not found or not exists(select from quiz_private.devices where address=src and player=who)
    then return null; end if;
  select d.player into peer from quiz_private.devices d join quiz_private.players p using(player)
    where address=dst and not p.suspended;
  if peer is null or peer=who or exists(select from quiz_private.blocks where
    (actor=who and target=peer) or (actor=peer and target=who)) then return null; end if;
  if op='send' then
    if (select count(*) from quiz_private.letters where sender=src and created>now()-interval '1 minute')>=30 then return null; end if;
    insert into quiz_private.letters(id,sender,recipient,message)
      values(packet->>'id',src,dst,packet) on conflict do nothing returning * into l;
  elsif op='undo' then
    update quiz_private.letters set message=packet,receipt=null where id=packet->>'id'
      and sender=src and recipient=dst and message->>'op'='send' returning * into l;
  elsif op in ('read','delivered') then
    update quiz_private.letters set receipt=packet where id=packet->>'id' and sender=dst and recipient=src
      and message->>'op'='send' and coalesce(receipt->>'op','') not in ('read',op) returning * into l;
  end if;
  if l.id is null then return null; end if;
  return jsonb_build_object('created',floor(extract(epoch from l.created)*1000),'message',l.message,'receipt',l.receipt);
end $$;

create function public.quiz_dm_moderate(device text, evidence text default null)
returns void language plpgsql security definer set search_path='' as $$
declare peer uuid;
begin
  select player into strict peer from quiz_private.devices where address=device;
  perform public.quiz_moderate(peer,evidence);
end $$;
revoke all on function public.quiz_dm_moderate(text,text) from public,anon;
grant execute on function public.quiz_dm_moderate(text,text) to authenticated;
revoke all on function public.quiz_sync(uuid,text), public.quiz_deliver(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.quiz_sync(uuid,text), public.quiz_deliver(uuid,jsonb) to service_role;
commit;
