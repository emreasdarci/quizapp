begin;

create table public.quiz_content_releases (
  version integer primary key check (version > 0),
  pack_path text not null check (pack_path ~ '^[a-zA-Z0-9._/-]+$' and position('..' in pack_path) = 0),
  covers_prefix text not null default 'covers' check (covers_prefix ~ '^[a-zA-Z0-9._/-]+$' and position('..' in covers_prefix) = 0),
  sha256 text not null check (sha256 ~ '^[a-f0-9]{64}$'),
  show_count integer not null default 0 check (show_count >= 0),
  question_count integer not null default 0 check (question_count >= 0),
  notes_tr text not null default '',
  notes_en text not null default '',
  published boolean not null default true,
  created_at timestamptz not null default now()
);

create index quiz_content_releases_pub_ver_idx
  on public.quiz_content_releases (version desc)
  where published;

alter table public.quiz_content_releases enable row level security;

revoke all on table public.quiz_content_releases from public, anon, authenticated;
grant select on table public.quiz_content_releases to anon, authenticated;

create policy "Anyone can read published quiz content releases"
  on public.quiz_content_releases
  for select
  to anon, authenticated
  using (published = true);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'quiz-content',
  'quiz-content',
  true,
  52428800,
  array[
    'application/gzip',
    'application/x-gzip',
    'application/octet-stream',
    'application/json',
    'image/jpeg',
    'image/png',
    'image/webp'
  ]
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Public read quiz-content objects" on storage.objects;
create policy "Public read quiz-content objects"
  on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'quiz-content');

commit;
