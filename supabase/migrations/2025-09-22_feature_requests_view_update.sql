-- Update public view to include comments_count for feature requests
-- Drop first to avoid column rename/order conflicts with CREATE OR REPLACE
drop view if exists public.feature_requests_public;

create view public.feature_requests_public as
select
  fr.id,
  fr.title,
  fr.description,
  fr.status,
  fr.tags,
  fr.votes_count,
  (select count(*) from public.feature_comments fc where fc.request_id = fr.id) as comments_count,
  fr.created_at
from public.feature_requests fr;


