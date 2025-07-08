-- Fix rating column type in reviews table
-- Run this in your Supabase SQL Editor

-- 1. First, drop the dependent view
DROP VIEW IF EXISTS user_favorites_with_relationships;

-- 2. Change rating column from numeric to integer
ALTER TABLE reviews 
ALTER COLUMN rating TYPE INTEGER USING rating::INTEGER;

-- 3. Recreate the view with the correct column type
CREATE OR REPLACE VIEW user_favorites_with_relationships AS
SELECT 
    r.id,
    r.user_id,
    r.item_type,
    r.item_id,
    r.display_order,
    r.created_at,
    r.rating,
    r.review,
    r.item_metadata,
    r.title,
    r.artist,
    r.album,
    r.image_url,
    r.updated_at,
    r.song_id,
    -- Profile columns (aliased to avoid conflicts)
    p.id as user_id_profile,
    p.username,
    p.display_name,
    p.avatar_url,
    p.bio,
    p.created_at as user_created_at,
    p.theme_preference,
    p.notification_settings,
    p.privacy_settings,
    p.website_links,
    p.name,
    p.photo_url,
    p.provider,
    p.password,
    p.has_onboarded,
    -- Aggregated counts
    COUNT(DISTINCT rl.user_id) as like_count,
    COUNT(DISTINCT rc.id) as comment_count,
    -- Current user like status
    EXISTS(
        SELECT 1 FROM review_likes rl2 
        WHERE rl2.review_id = r.id 
        AND rl2.user_id = auth.uid()
    ) as is_liked_by_current_user
FROM reviews r
LEFT JOIN profiles p ON p.id = r.user_id
LEFT JOIN review_likes rl ON rl.review_id = r.id
LEFT JOIN review_comments rc ON rc.review_id = r.id
GROUP BY r.id, p.id;

-- 4. Add the missing unique constraint if it doesn't exist
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.table_constraints 
        WHERE constraint_name = 'reviews_unique_user_item' 
        AND table_name = 'reviews'
    ) THEN
        ALTER TABLE reviews 
        ADD CONSTRAINT reviews_unique_user_item 
        UNIQUE (user_id, item_type, item_id);
    END IF;
END $$;

-- 5. Ensure RLS is enabled
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;

-- 6. Drop and recreate policies to ensure they're correct
DROP POLICY IF EXISTS "Reviews are viewable by everyone." ON reviews;
DROP POLICY IF EXISTS "Users can manage their own reviews." ON reviews;

CREATE POLICY "Reviews are viewable by everyone." ON reviews
  FOR SELECT USING (true);

CREATE POLICY "Users can manage their own reviews." ON reviews
  FOR ALL USING (auth.uid() = user_id);

-- 7. Add missing indexes for performance
CREATE INDEX IF NOT EXISTS reviews_user_id_idx ON reviews(user_id);
CREATE INDEX IF NOT EXISTS reviews_item_type_idx ON reviews(item_type);
CREATE INDEX IF NOT EXISTS reviews_user_item_idx ON reviews(user_id, item_type);
CREATE INDEX IF NOT EXISTS reviews_created_at_idx ON reviews(created_at DESC);

-- 8. Grant permissions on the view
GRANT SELECT ON user_favorites_with_relationships TO authenticated, anon;

-- Success message
SELECT 'Rating column type and view fixed successfully!' as status; 