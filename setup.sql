-- Kulloftet arts: database + storage setup for Supabase.
-- Paste this whole file into Supabase → SQL Editor → New query, then click Run.
-- Safe to run again (e.g. after an update): it only adds what's missing.
-- Only the signed-in crew account (created from the invite link) can read or write anything.

-- Works on the wall
create table if not exists public.posts (
  id          uuid primary key default gen_random_uuid(),
  path        text not null,
  kind        text not null check (kind in ('image','video')),
  title       text not null check (char_length(title) between 1 and 80),
  caption     text not null default '' check (char_length(caption) <= 140),
  author      text not null check (char_length(author) between 1 and 40),
  device      text not null check (char_length(device) <= 64),
  created_at  timestamptz not null default now()
);

-- "Ha!" laughs: one per browser per work, removed automatically with the work
create table if not exists public.laughs (
  post_id  uuid not null references public.posts(id) on delete cascade,
  device   text not null check (char_length(device) <= 64),
  primary key (post_id, device)
);

alter table public.posts  enable row level security;
alter table public.laughs enable row level security;

drop policy if exists "crew only" on public.posts;
drop policy if exists "crew only" on public.laughs;
create policy "crew only" on public.posts  for all to authenticated using (true) with check (true);
create policy "crew only" on public.laughs for all to authenticated using (true) with check (true);

-- Comments: text, a GIPHY GIF, an uploaded GIF/photo, or a mix
create table if not exists public.comments (
  id          uuid primary key default gen_random_uuid(),
  post_id     uuid not null references public.posts(id) on delete cascade,
  body        text not null default '' check (char_length(body) <= 500),
  gif_url     text check (gif_url is null or gif_url ~ '^https://media[0-9]*\.giphy\.com/'),
  gif_path    text,
  author      text not null check (char_length(author) between 1 and 40),
  device      text not null check (char_length(device) <= 64),
  created_at  timestamptz not null default now(),
  check (char_length(body) > 0 or gif_url is not null or gif_path is not null)
);
create index if not exists comments_post_idx on public.comments (post_id, created_at);
alter table public.comments enable row level security;
drop policy if exists "crew only" on public.comments;
create policy "crew only" on public.comments for all to authenticated using (true) with check (true);

-- Let the signed-in crew account use the tables through the API
-- (newer Supabase projects don't grant this automatically). Nothing is granted to anon.
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.posts, public.laughs, public.comments to authenticated;
revoke all on public.posts, public.laughs, public.comments from anon;

-- Live updates for everyone who has the page open (safe to run again)
do $$
declare t text;
begin
  foreach t in array array['posts','laughs','comments'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Private storage bucket for the images and videos (50 MB per file)
insert into storage.buckets (id, name, public, file_size_limit)
values ('art', 'art', false, 52428800)
on conflict (id) do update set public = false, file_size_limit = 52428800;

drop policy if exists "crew read art"   on storage.objects;
drop policy if exists "crew upload art" on storage.objects;
drop policy if exists "crew delete art" on storage.objects;
create policy "crew read art"   on storage.objects for select to authenticated using (bucket_id = 'art');
create policy "crew upload art" on storage.objects for insert to authenticated with check (bucket_id = 'art');
create policy "crew delete art" on storage.objects for delete to authenticated using (bucket_id = 'art');
