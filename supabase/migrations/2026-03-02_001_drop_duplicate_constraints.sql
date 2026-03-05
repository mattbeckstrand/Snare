-- Migration: Drop duplicate constraints leftover from user_favorites -> reviews rename
-- Date: 2026-03-02
-- Tier: 1 (Safe Cleanup) — zero risk, no behavior change
-- Rollback: Re-create dropped constraints with same column sets

BEGIN;

-- reviews: keep reviews_unique_user_item, drop 2 legacy duplicates
ALTER TABLE public.reviews DROP CONSTRAINT IF EXISTS user_favorites_unique_user_item;
ALTER TABLE public.reviews DROP CONSTRAINT IF EXISTS user_favorites_user_id_item_type_item_id_key;

-- user_relationships: keep user_relationships_unique_follow, drop auto-generated duplicate
ALTER TABLE public.user_relationships DROP CONSTRAINT IF EXISTS user_relationships_follower_id_following_id_key;

-- comment_likes: keep comment_likes_unique_user_comment, drop duplicate
ALTER TABLE public.comment_likes DROP CONSTRAINT IF EXISTS unique_comment_like;

COMMIT;
