-- Admin RPCs and RLS policies for managing feature requests/comments

-- Helper: check admin
create or replace function public._is_admin(p_user uuid)
returns boolean
language sql
as $$
  select exists(
    select 1 from public.profiles
    where id = p_user and is_admin = true
  );
$$;

-- Policies to allow admins to update/delete
drop policy if exists upd_feature_requests_admin on public.feature_requests;
create policy upd_feature_requests_admin on public.feature_requests
for update using (_is_admin(auth.uid())) with check (_is_admin(auth.uid()));

drop policy if exists del_feature_requests_admin on public.feature_requests;
create policy del_feature_requests_admin on public.feature_requests
for delete using (_is_admin(auth.uid()));

drop policy if exists del_feature_comments_admin on public.feature_comments;
create policy del_feature_comments_admin on public.feature_comments
for delete using (_is_admin(auth.uid()));

-- Admin list with identities and up/down split counts
create or replace function public.admin_list_feature_requests(p_search text default null, p_limit int default 100, p_offset int default 0)
returns table (
  id uuid,
  title text,
  description text,
  status text,
  tags text[],
  votes_count int,
  upvotes int,
  downvotes int,
  created_by uuid,
  created_at timestamptz
)
language sql
as $$
  select fr.id, fr.title, fr.description, fr.status, fr.tags, fr.votes_count,
         coalesce((select count(*) from public.feature_votes v where v.request_id = fr.id and v.vote_value = 1),0) as upvotes,
         coalesce((select count(*) from public.feature_votes v where v.request_id = fr.id and v.vote_value = -1),0) as downvotes,
         fr.created_by, fr.created_at
  from public.feature_requests fr
  where _is_admin(auth.uid())
    and (p_search is null or fr.title ilike '%'||p_search||'%' or fr.description ilike '%'||p_search||'%')
  order by fr.votes_count desc, fr.created_at desc
  limit p_limit offset p_offset;
$$;

-- Admin list comments with identities
create or replace function public.admin_list_feature_comments(p_request_id uuid)
returns table (
  id uuid,
  request_id uuid,
  body text,
  created_at timestamptz,
  user_id uuid
)
language sql
as $$
  select c.id, c.request_id, c.body, c.created_at, c.user_id
  from public.feature_comments c
  where _is_admin(auth.uid()) and c.request_id = p_request_id
  order by c.created_at asc;
$$;

-- Admin set status
create or replace function public.admin_set_feature_status(p_request_id uuid, p_status text)
returns void
language plpgsql
as $$
begin
  if not _is_admin(auth.uid()) then
    raise exception 'Not authorized';
  end if;
  if p_status not in ('open','planned','in_progress','done','declined') then
    raise exception 'Invalid status';
  end if;
  update public.feature_requests set status = p_status where id = p_request_id;
end;
$$;

-- Admin delete request/comment
create or replace function public.admin_delete_feature_request(p_request_id uuid)
returns void language plpgsql as $$
begin
  if not _is_admin(auth.uid()) then raise exception 'Not authorized'; end if;
  delete from public.feature_requests where id = p_request_id;
end; $$;

create or replace function public.admin_delete_feature_comment(p_comment_id uuid)
returns void language plpgsql as $$
begin
  if not _is_admin(auth.uid()) then raise exception 'Not authorized'; end if;
  delete from public.feature_comments where id = p_comment_id;
end; $$;


