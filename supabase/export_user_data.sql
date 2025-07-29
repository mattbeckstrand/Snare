create or replace function export_user_data(p_user_id uuid)
returns jsonb as $$
declare
  user_data jsonb;
begin
  select jsonb_build_object(
    'profile', (select to_jsonb(t) from profiles t where t.id = p_user_id),
    'favorites', (select jsonb_agg(to_jsonb(t)) from user_favorites t where t.user_id = p_user_id),
    'listening_history', (select jsonb_agg(to_jsonb(t)) from listening_history t where t.user_id = p_user_id),
    'reviews', (select jsonb_agg(to_jsonb(t)) from reviews t where t.user_id = p_user_id),
    'review_likes', (select jsonb_agg(to_jsonb(t)) from review_likes t where t.user_id = p_user_id),
    'comments', (select jsonb_agg(to_jsonb(t)) from "comments" t where t.user_id = p_user_id),
    'comment_likes', (select jsonb_agg(to_jsonb(t)) from comment_likes t where t.user_id = p_user_id),
    'discoveries', (select jsonb_agg(to_jsonb(t)) from discoveries t where t.user_id = p_user_id),
    'discovery_comments', (select jsonb_agg(to_jsonb(t)) from discovery_comments t where t.user_id = p_user_id),
    'reposts', (select jsonb_agg(to_jsonb(t)) from reposts t where t.user_id = p_user_id),
    'followers', (select jsonb_agg(json_build_object('id', f.id, 'username', p.username, 'followed_at', f.created_at)) from follows f join profiles p on f.follower_id = p.id where f.followed_id = p_user_id),
    'following', (select jsonb_agg(json_build_object('id', f.id, 'username', p.username, 'following_since', f.created_at)) from follows f join profiles p on f.followed_id = p.id where f.follower_id = p_user_id),
    'platform_connections', (select jsonb_agg(to_jsonb(t)) from platform_connections t where t.user_id = p_user_id)
  )
  into user_data;

  return user_data;
end;
$$ language plpgsql security definer;