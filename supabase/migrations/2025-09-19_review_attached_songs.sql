-- Create table to store ordered, relational attachments (favorite tracks) for reviews
create table if not exists public.review_attached_songs (
  id uuid primary key default extensions.uuid_generate_v4(),
  review_id uuid not null references public.reviews(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  song_id uuid not null references public.songs(id) on delete cascade,
  display_order integer not null,
  role text not null default 'favorite' check (role in ('favorite','mention','highlight')),
  confidence real null check (confidence >= 0 and confidence <= 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (review_id, song_id)
);

create index if not exists idx_review_attached_songs_review_order
  on public.review_attached_songs (review_id, display_order);

create index if not exists idx_review_attached_songs_user_song
  on public.review_attached_songs (user_id, song_id);

-- Backfill from legacy JSONB metadata (attachedSongIds)
with src as (
  select
    r.id as review_id,
    r.user_id,
    jsonb_array_elements_text(r.item_metadata->'attachedSongIds') with ordinality elem(song_id_text, ord)
  from public.reviews r
  where r.item_metadata ? 'attachedSongIds'
)
insert into public.review_attached_songs (review_id, user_id, song_id, display_order, role)
select
  s.review_id,
  s.user_id,
  s.song_id_text::uuid,
  (s.ord - 1)::int,
  'favorite'
from src s
on conflict (review_id, song_id) do nothing;


