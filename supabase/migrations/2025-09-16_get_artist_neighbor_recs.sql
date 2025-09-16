-- Artist-level similar users → song recs
-- Computes top-k neighbors by artist overlap with recency decay and returns unseen songs ranked by neighbor score and freshness.

create or replace function public.get_artist_neighbor_recs(uid uuid, lookback_days int, k_neighbors int, rec_limit int, artist_cap int)
returns table(song_id uuid)
language sql
stable
as $$
-- User's recent artists with recency decay
with me_recent as (
  select s.artist, max(lh.timestamp) as last_played_at,
         sum(exp(-extract(epoch from (now() - lh.timestamp))/86400.0/30.0)) as w
  from listening_history lh
  join songs s on s.id = lh.song_id
  where lh.user_id = uid
    and lh.timestamp >= now() - (lookback_days || ' days')::interval
  group by s.artist
),
all_recent as (
  select lh.user_id, s.artist, lh.timestamp
  from listening_history lh
  join songs s on s.id = lh.song_id
  where lh.timestamp >= now() - (lookback_days || ' days')::interval
),
user_artist_weights as (
  select user_id, artist,
         sum(exp(-extract(epoch from (now() - timestamp))/86400.0/30.0)) as w
  from all_recent
  group by user_id, artist
),
overlap as (
  select uaw.user_id as neighbor_user_id,
         sum(least(uaw.w, mr.w)) as common_w,
         sum(uaw.w) as neighbor_w,
         (select sum(w) from me_recent) as me_w
  from user_artist_weights uaw
  join me_recent mr using (artist)
  where uaw.user_id <> uid
  group by uaw.user_id
),
neighbors as (
  select neighbor_user_id,
         common_w / nullif(sqrt(neighbor_w * me_w), 0) as sim_score
  from overlap
  where common_w >= 1.0 -- small floor
  order by sim_score desc nulls last
  limit greatest(1, coalesce(k_neighbors, 30))
),
neighbor_songs as (
  select lh.song_id,
         lh.user_id as source_user_id,
         n.sim_score,
         max(lh.timestamp) as last_played_at
  from listening_history lh
  join neighbors n on n.neighbor_user_id = lh.user_id
  where not exists (
    select 1 from listening_history me
    where me.user_id = uid and me.song_id = lh.song_id
  )
  and not exists (
    select 1 from user_seen_songs us where us.user_id = uid and us.song_uuid = lh.song_id
  )
  group by lh.song_id, lh.user_id, n.sim_score
),
-- Per-artist exposure to dampen oversaturation
artist_exposure as (
  select s.artist,
         coalesce(sum(case when me.user_id is not null then 1.0 else 0.0 end), 0.0) as listened_cnt,
         coalesce(sum(case when us.user_id is not null then 1.0 else 0.0 end), 0.0) as seen_cnt
  from songs s
  left join listening_history me on me.song_id = s.id and me.user_id = uid and me.timestamp >= now() - interval '180 days'
  left join user_seen_songs us on us.song_uuid = s.id and us.user_id = uid
  group by s.artist
),
ranked as (
  select ns.song_id,
         max(ns.sim_score) * exp(-extract(epoch from (now() - max(ns.last_played_at)))/86400.0/10.0)
           * (
              1.0 / sqrt(
                1.0
                + coalesce(max(ax.listened_cnt) * 0.5, 0.0)
                + coalesce(max(ax.seen_cnt) * 1.0, 0.0)
              )
            ) as score,
         max(ns.last_played_at) as last_played_at,
         s.artist
  from neighbor_songs ns
  join songs s on s.id = ns.song_id
  left join artist_exposure ax on ax.artist = s.artist
  group by ns.song_id, s.artist
),
cap_enforced as (
  select song_id, score, last_played_at, artist,
         row_number() over (partition by artist order by score desc nulls last, last_played_at desc nulls last) as rn
  from ranked
)
select song_id
from cap_enforced
where rn <= greatest(1, coalesce(artist_cap, 3))
order by score desc nulls last, last_played_at desc nulls last
limit greatest(1, coalesce(rec_limit, 200));
$$;

revoke all on function public.get_artist_neighbor_recs(uuid, int, int, int, int) from anon;
grant execute on function public.get_artist_neighbor_recs(uuid, int, int, int, int) to authenticated;


