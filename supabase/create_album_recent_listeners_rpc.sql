-- SQL: RPC to fetch unique recent listeners for an album by album_id

create or replace function public.album_recent_listeners(p_album text, p_artist text, p_limit integer default 100)
returns setof profiles
language sql
security definer
set search_path = public
as $$
  select distinct on (p.id) p.*
  from listening_history lh
  join songs s on s.id = lh.song_id
  join profiles p on p.id = lh.user_id
  where s.album ilike p_album
    and s.artist ilike '%' || p_artist || '%'
  order by p.id, lh.timestamp desc
  limit p_limit;
$$;

grant execute on function public.album_recent_listeners(text, text, integer) to anon, authenticated; 