-- SQL: RPC to fetch top-played songs for the current UTC week
-- Returns up to `p_limit` rows ordered by descending play count
-- Run this in Supabase SQL editor or include it in migrations

create or replace function public.get_top_songs_this_week(p_limit integer default 10)
returns table (song_id uuid, play_count bigint)
language sql
security definer
set search_path = public
as $$
  with window_start as (
    -- Rolling 7-day window ending now (UTC)
    select (timezone('utc', now()) - interval '7 days') as start_ts
  )
  select lh.song_id,
         count(*)::bigint as play_count
  from listening_history lh, window_start ws
  where lh.timestamp >= ws.start_ts
  group by lh.song_id
  order by play_count desc
  limit p_limit;
$$;

-- Permissions stay the same
grant execute on function public.get_top_songs_this_week(integer) to anon, authenticated; 