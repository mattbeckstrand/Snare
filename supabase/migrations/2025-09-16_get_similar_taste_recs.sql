-- Create or replace RPC to fetch similar-taste recommendations
-- Note: avoid reserved keywords; use rec_limit instead of limit

create or replace function public.get_similar_taste_recs(uid uuid, lookback_days int, rec_limit int)
returns table(song_id uuid)
language sql
stable
as $$
with me_recent as (
  select distinct song_id
  from listening_history
  where user_id = uid
    and timestamp >= now() - (lookback_days || ' days')::interval
),
recent_plays as (
  select user_id, song_id, timestamp
  from listening_history
  where timestamp >= now() - (lookback_days || ' days')::interval
),
overlap as (
  select o.user_id as neighbor_user_id, count(*)::float as common_songs
  from recent_plays o
  join me_recent m using (song_id)
  where o.user_id <> uid
  group by o.user_id
),
sizes as (
  select user_id, count(distinct song_id)::float as recent_song_count
  from recent_plays
  group by user_id
),
neighbors as (
  select
    ov.neighbor_user_id,
    ov.common_songs
      / nullif(sqrt(
          (select recent_song_count from sizes where user_id = uid)
          * (select recent_song_count from sizes where user_id = ov.neighbor_user_id)
        ), 0.0) as sim_score
  from overlap ov
  where ov.common_songs >= 2
),
neighbor_songs as (
  select
    rp.song_id,
    rp.user_id as source_user_id,
    n.sim_score,
    max(rp.timestamp) as last_played_at
  from recent_plays rp
  join neighbors n on n.neighbor_user_id = rp.user_id
  where not exists (
    select 1 from listening_history h where h.user_id = uid and h.song_id = rp.song_id
  )
  group by rp.song_id, rp.user_id, n.sim_score
),
ranked as (
  select
    song_id,
    max(n.sim_score) as score,
    max(last_played_at) as last_played_at
  from neighbor_songs n
  group by song_id
)
select song_id
from ranked
order by score desc nulls last, last_played_at desc nulls last
limit greatest(1, coalesce(rec_limit, 100));
$$;

revoke all on function public.get_similar_taste_recs(uuid, int, int) from anon;
grant execute on function public.get_similar_taste_recs(uuid, int, int) to authenticated;


