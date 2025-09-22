-- Remove tags from feature requests to improve performance

-- Drop and recreate view without tags
drop view if exists public.feature_requests_public;

create view public.feature_requests_public as
select
  fr.id,
  fr.title,
  fr.description,
  fr.status,
  fr.votes_count,
  (select count(*) from public.feature_comments fc where fc.request_id = fr.id) as comments_count,
  fr.created_at
from public.feature_requests fr;

-- Remove tags column from table
alter table public.feature_requests drop column if exists tags;

-- Update RPC to not use tags
create or replace function public.create_feature_request(p_title text, p_description text)
returns uuid
language plpgsql
as $$
declare
  v_user uuid := auth.uid();
  v_id uuid;
begin
  if v_user is null then
    raise exception 'Not authenticated';
  end if;
  insert into public.feature_requests(id, title, description, created_by)
  values (gen_random_uuid(), p_title, p_description, v_user)
  returning id into v_id;
  return v_id;
end;
$$;
