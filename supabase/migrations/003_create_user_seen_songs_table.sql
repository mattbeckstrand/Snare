-- Create user_seen_songs table to track which songs a user has encountered
create table if not exists public.user_seen_songs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  song_uuid uuid not null,
  seen_at timestamptz not null default now(),
  context text
);

-- Indexes for fast lookups
create index if not exists idx_user_seen_songs_user on public.user_seen_songs(user_id);
create index if not exists idx_user_seen_songs_song on public.user_seen_songs(song_uuid);
create index if not exists idx_user_seen_songs_context on public.user_seen_songs(context);

-- Unique pair (user_id, song_uuid) via index to avoid duplicate constraint name conflicts
create unique index if not exists ux_user_seen_songs_user_song on public.user_seen_songs(user_id, song_uuid);

-- Enable RLS
alter table public.user_seen_songs enable row level security;

-- RLS Policies
do $$ begin
  create policy "Users can select their seen songs" on public.user_seen_songs for select using (auth.uid() = user_id);
exception when duplicate_object then null; end $$;

do $$ begin
  create policy "Users can insert their seen songs" on public.user_seen_songs for insert with check (auth.uid() = user_id);
exception when duplicate_object then null; end $$;

do $$ begin
  create policy "Users can update their seen songs" on public.user_seen_songs for update using (auth.uid() = user_id);
exception when duplicate_object then null; end $$;


