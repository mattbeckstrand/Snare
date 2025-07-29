-- SQL: RPC to retrieve listen and share counts for an artist (case-insensitive match)
-- Usage: select * from public.artist_listen_stats('Whirr');

create or replace function public.artist_listen_stats(p_artist text)
returns table (listen_count bigint, share_count bigint)
language sql
security definer
set search_path = public
as $$
  select
    count(*)::bigint as listen_count,
    count(*) filter (where lh.is_promoted) ::bigint as share_count
  from listening_history lh
  join songs s on s.id = lh.song_id
  where s.artist ilike '%' || p_artist || '%';
$$;

grant execute on function public.artist_listen_stats(text) to anon, authenticated; 