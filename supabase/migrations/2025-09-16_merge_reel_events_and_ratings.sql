-- Merge reels_ratings into reel_events and make ratings first-class events

-- 0) Ensure reel_events table exists with canonical schema
create table if not exists public.reel_events (
  id uuid not null default gen_random_uuid (),
  user_id uuid not null,
  song_id uuid not null,
  event_type text not null,
  started_at timestamp with time zone null,
  ended_at timestamp with time zone null,
  dwell_seconds real null,
  pct_watched real null,
  session_id uuid null,
  position_in_session integer null,
  context jsonb not null default '{}'::jsonb,
  rating text null,
  added_to_library boolean not null default false,
  constraint reel_events_pkey primary key (id),
  constraint reel_events_song_id_fkey foreign KEY (song_id) references songs (id),
  constraint reel_events_user_id_fkey foreign KEY (user_id) references auth.users (id) on delete cascade,
  constraint reel_events_event_type_check check (
    (
      event_type = any (
        array[
          'impression_start'::text,
          'impression_end'::text,
          'rewind'::text,
          'mute'::text,
          'unmute'::text,
          'share'::text,
          'opened_song'::text,
          'opened_artist'::text,
          'added_to_library'::text,
          'thumbs_up'::text,
          'thumbs_down'::text,
          'neutral'::text
        ]
      )
    )
  )
) TABLESPACE pg_default;

-- 1) Ensure reel_events has the superset schema (add rating column and widen event_type)
do $$ begin
  alter table public.reel_events add column if not exists rating text null;
exception when duplicate_column then null; end $$;

-- Ensure added_to_library is a standard boolean, not a generated column
do $$
declare
  is_generated boolean := false;
begin
  -- detect if column exists and is generated
  select (a.attgenerated <> '') into is_generated
  from pg_attribute a
  join pg_class c on c.oid = a.attrelid
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relname = 'reel_events' and a.attname = 'added_to_library' and a.attnum > 0;

  if is_generated then
    execute 'alter table public.reel_events drop column added_to_library';
  end if;
exception when others then null;
end $$;

do $$ begin
  alter table public.reel_events add column if not exists added_to_library boolean not null default false;
exception when duplicate_column then null; end $$;

-- Backfill flag based on event_type
update public.reel_events set added_to_library = true where event_type = 'added_to_library' and added_to_library is distinct from true;

-- Ensure user_id FK references auth.users (not profiles) to avoid FK misses
do $$ begin
  alter table public.reel_events drop constraint if exists reel_events_user_id_fkey;
  alter table public.reel_events add constraint reel_events_user_id_fkey foreign key (user_id) references auth.users(id) on delete cascade;
exception when others then null; end $$;

-- Extend event_type check to include rating values if not already present
do $$
begin
  alter table public.reel_events drop constraint if exists reel_events_event_type_check;
  alter table public.reel_events add constraint reel_events_event_type_check check (
    event_type = any (array[
      'impression_start',
      'impression_end',
      'rewind',
      'mute',
      'unmute',
      'share',
      'opened_song',
      'opened_artist',
      'added_to_library',
      'thumbs_up',
      'thumbs_down',
      'neutral'
    ])
  );
exception when others then null; -- tolerate on repeated runs
end $$;

-- Skip backfill if legacy table was already dropped
do $$
begin
  if to_regclass('public.reels_ratings') is not null then
    insert into public.reel_events (
      id, user_id, song_id, event_type, started_at, ended_at, dwell_seconds, pct_watched, session_id, position_in_session, context, rating
    )
    select
      r.id,
      r.user_id,
      r.song_id,
      r.rating as event_type,
      r.timestamp as started_at,
      r.timestamp as ended_at,
      null::real as dwell_seconds,
      null::real as pct_watched,
      null::uuid as session_id,
      null::int as position_in_session,
      r.context,
      r.rating
    from public.reels_ratings r
    on conflict (id) do nothing;
  end if;
end $$;

-- 3) Helpful indexes
create index if not exists idx_reel_events_user on public.reel_events using btree (user_id);
create index if not exists idx_reel_events_song on public.reel_events using btree (song_id);
create index if not exists idx_reel_events_event_type on public.reel_events using btree (event_type);
create index if not exists idx_reel_events_started_at on public.reel_events using btree (started_at);
create index if not exists idx_reel_events_added_to_library on public.reel_events using btree (added_to_library);

-- 4) Optional: keep source table for safety. If you want to drop later, uncomment.
-- drop table if exists public.reels_ratings;

-- 5) RLS: ensure only owners can access their rows
alter table public.reel_events enable row level security;
do $$ begin
  create policy "Users can select their reel events" on public.reel_events for select using (auth.uid() = user_id);
exception when duplicate_object then null; end $$;
do $$ begin
  create policy "Users can insert their reel events" on public.reel_events for insert with check (auth.uid() = user_id);
exception when duplicate_object then null; end $$;
do $$ begin
  create policy "Users can update their reel events" on public.reel_events for update using (auth.uid() = user_id);
exception when duplicate_object then null; end $$;


