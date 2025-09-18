-- Avatar carousel performance: index and RPC for last listen per user
-- 1) Index to accelerate latest-per-user lookups
create index if not exists idx_listening_history_user_ts_desc
  on public.listening_history (user_id, timestamp desc);

-- 2) RPC: batch_last_listen_at(user_ids uuid[], since timestamptz default null)
-- Returns the most recent listening timestamp per provided user_id, optionally filtered by a lower bound
create or replace function public.batch_last_listen_at(
  p_user_ids uuid[],
  p_since timestamptz default null
)
returns table(
  user_id uuid,
  last_listen_at timestamptz
)
language sql
stable
as $$
  with filtered as (
    select lh.user_id, lh.timestamp
    from public.listening_history lh
    where lh.user_id = any(p_user_ids)
      and (p_since is null or lh.timestamp > p_since)
  ), ranked as (
    select user_id, timestamp,
           row_number() over (partition by user_id order by timestamp desc) as rn
    from filtered
  )
  select user_id, timestamp as last_listen_at
  from ranked
  where rn = 1;
$$;

-- Grant execute to anon/authenticated as needed (adjust to your security model)
grant execute on function public.batch_last_listen_at(uuid[], timestamptz) to anon, authenticated, service_role;


