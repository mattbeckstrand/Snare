-- Feature Requests, Votes, and Comments
-- Creates tables, indexes, RLS, and simple views for public consumption (no author/voter identity exposed)

-- Enable required extension if not present
create extension if not exists pgcrypto;

-- Tables
create table if not exists public.feature_requests (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 4 and 120),
  description text not null check (char_length(description) between 10 and 5000),
  status text not null default 'open' check (status in ('open','planned','in_progress','done','declined')),
  tags text[] not null default '{}',
  votes_count integer not null default 0,
  created_by uuid not null,
  created_at timestamptz not null default now()
);

comment on table public.feature_requests is 'User-submitted feature requests. votes_count is maintained via triggers; created_by is private.';

create table if not exists public.feature_votes (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.feature_requests(id) on delete cascade,
  user_id uuid not null,
  vote_value smallint not null default 1 check (vote_value in (-1, 1)),
  created_at timestamptz not null default now(),
  unique (request_id, user_id)
);

comment on table public.feature_votes is 'One vote per user per request.';

create table if not exists public.feature_comments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.feature_requests(id) on delete cascade,
  user_id uuid not null,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now()
);

comment on table public.feature_comments is 'Comments on feature requests. User identities are hidden in public view.';

-- Indexes
create index if not exists idx_feature_requests_created_at on public.feature_requests(created_at desc);
create index if not exists idx_feature_requests_status on public.feature_requests(status);
create index if not exists idx_feature_votes_request on public.feature_votes(request_id);
create index if not exists idx_feature_votes_user on public.feature_votes(user_id);
create index if not exists idx_feature_comments_request on public.feature_comments(request_id);
create index if not exists idx_feature_comments_created on public.feature_comments(created_at);

-- Triggers to maintain votes_count
create or replace function public._feature_votes_inc() returns trigger as $$
begin
  update public.feature_requests set votes_count = votes_count + new.vote_value where id = new.request_id;
  return new;
end;
$$ language plpgsql;

create or replace function public._feature_votes_dec() returns trigger as $$
begin
  update public.feature_requests set votes_count = votes_count - old.vote_value where id = old.request_id;
  return old;
end;
$$ language plpgsql;

create or replace function public._feature_votes_upd() returns trigger as $$
begin
  if new.vote_value <> old.vote_value then
    update public.feature_requests set votes_count = votes_count + (new.vote_value - old.vote_value) where id = new.request_id;
  end if;
  return new;
end;
$$ language plpgsql;

drop trigger if exists trg_feature_votes_inc on public.feature_votes;
create trigger trg_feature_votes_inc after insert on public.feature_votes
for each row execute function public._feature_votes_inc();

drop trigger if exists trg_feature_votes_dec on public.feature_votes;
create trigger trg_feature_votes_dec after delete on public.feature_votes
for each row execute function public._feature_votes_dec();

drop trigger if exists trg_feature_votes_upd on public.feature_votes;
create trigger trg_feature_votes_upd after update of vote_value on public.feature_votes
for each row execute function public._feature_votes_upd();

-- RLS
alter table public.feature_requests enable row level security;
alter table public.feature_votes enable row level security;
alter table public.feature_comments enable row level security;

-- Policies: Feature Requests
drop policy if exists sel_feature_requests_all on public.feature_requests;
create policy sel_feature_requests_all on public.feature_requests
for select using (true);

drop policy if exists ins_feature_requests_auth on public.feature_requests;
create policy ins_feature_requests_auth on public.feature_requests
for insert with check (auth.uid() is not null and created_by = auth.uid());

-- No public update/delete by default (admin can manage via service role)

-- Policies: Feature Votes
drop policy if exists sel_feature_votes_self on public.feature_votes;
create policy sel_feature_votes_self on public.feature_votes
for select using (auth.uid() is not null and user_id = auth.uid());

drop policy if exists ins_feature_votes_self on public.feature_votes;
create policy ins_feature_votes_self on public.feature_votes
for insert with check (auth.uid() is not null and user_id = auth.uid());

drop policy if exists del_feature_votes_self on public.feature_votes;
create policy del_feature_votes_self on public.feature_votes
for delete using (auth.uid() is not null and user_id = auth.uid());

-- Policies: Feature Comments
drop policy if exists sel_feature_comments_all on public.feature_comments;
create policy sel_feature_comments_all on public.feature_comments
for select using (true);

drop policy if exists ins_feature_comments_self on public.feature_comments;
create policy ins_feature_comments_self on public.feature_comments
for insert with check (auth.uid() is not null and user_id = auth.uid());

-- Views without identity fields
create or replace view public.feature_requests_public as
select
  fr.id,
  fr.title,
  fr.description,
  fr.status,
  fr.tags,
  fr.votes_count,
  fr.created_at
from public.feature_requests fr;

create or replace view public.feature_comments_public as
select
  fc.id,
  fc.request_id,
  fc.body,
  fc.created_at
from public.feature_comments fc;

-- Helper RPCs
create or replace function public.toggle_feature_vote(p_request_id uuid, p_vote_value smallint)
returns void
language plpgsql
as $$
declare
  v_user uuid := auth.uid();
  v_existing smallint;
begin
  if v_user is null then
    raise exception 'Not authenticated';
  end if;
  if p_vote_value not in (-1, 1) then
    raise exception 'Invalid vote value';
  end if;

  select vote_value into v_existing from public.feature_votes where request_id = p_request_id and user_id = v_user;
  if found then
    if v_existing = p_vote_value then
      -- same vote again => remove (unvote)
      delete from public.feature_votes where request_id = p_request_id and user_id = v_user;
    else
      -- switch vote
      update public.feature_votes set vote_value = p_vote_value where request_id = p_request_id and user_id = v_user;
    end if;
  else
    insert into public.feature_votes(request_id, user_id, vote_value) values (p_request_id, v_user, p_vote_value);
  end if;
end;
$$;

create or replace function public.user_votes_for_requests()
returns table(request_id uuid, vote_value smallint)
language sql
security definer
as $$
  select request_id, vote_value from public.feature_votes where user_id = auth.uid();
$$;

create or replace function public.create_feature_request(p_title text, p_description text, p_tags text[] default '{}')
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
  insert into public.feature_requests(id, title, description, tags, created_by)
  values (gen_random_uuid(), p_title, p_description, coalesce(p_tags, '{}'), v_user)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.add_feature_comment(p_request_id uuid, p_body text)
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
  insert into public.feature_comments(id, request_id, user_id, body)
  values (gen_random_uuid(), p_request_id, v_user, p_body)
  returning id into v_id;
  return v_id;
end;
$$;


