-- Create reels_ratings table
create table if not exists public.reels_ratings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  song_id uuid not null references public.songs(id) on delete cascade,
  rating text not null check (rating in ('thumbs_up', 'thumbs_down', 'neutral')),
  timestamp timestamptz not null default now(),
  context jsonb not null default '{}'::jsonb,
  constraint unique_user_song unique (user_id, song_id)
);

-- Indexes
create index if not exists idx_reels_ratings_user on public.reels_ratings(user_id);
create index if not exists idx_reels_ratings_song on public.reels_ratings(song_id);
create index if not exists idx_reels_ratings_rating on public.reels_ratings(rating);
create index if not exists idx_reels_ratings_timestamp on public.reels_ratings(timestamp);

-- Enable RLS
alter table public.reels_ratings enable row level security;

-- Policies
do $$ begin
  create policy "Users can select their ratings" on public.reels_ratings for select using (auth.uid() = user_id);
exception when duplicate_object then null; end $$;

do $$ begin
  create policy "Users can insert their ratings" on public.reels_ratings for insert with check (auth.uid() = user_id);
exception when duplicate_object then null; end $$;

do $$ begin
  create policy "Users can update their ratings" on public.reels_ratings for update using (auth.uid() = user_id);
exception when duplicate_object then null; end $$;


