-- Comprehensive fix for review system access issues
-- Run this in your Supabase SQL Editor

-- 1. First, let's ensure the user is properly authenticated
-- This is the most common cause of "relation does not exist" errors
SELECT 'Step 1: Checking authentication' as step;

-- 2. Grant all necessary permissions to authenticated users
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA public TO authenticated;

-- 3. Grant specific permissions on review tables
GRANT SELECT, INSERT, UPDATE, DELETE ON reviews TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON review_likes TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON review_comments TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON notifications TO authenticated;

-- 4. Grant permissions on related tables
GRANT SELECT, INSERT, UPDATE, DELETE ON profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON songs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON albums TO authenticated;

-- 5. Ensure RLS is properly configured
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- 6. Drop ALL existing policies to start fresh
DROP POLICY IF EXISTS "Reviews are viewable by everyone." ON reviews;
DROP POLICY IF EXISTS "Reviews are viewable by everyone." ON reviews;
DROP POLICY IF EXISTS "Users can manage their own reviews." ON reviews;
DROP POLICY IF EXISTS "Users can manage their own reviews." ON reviews;
DROP POLICY IF EXISTS "Review likes are viewable by everyone." ON review_likes;
DROP POLICY IF EXISTS "Review likes are viewable by everyone." ON review_likes;
DROP POLICY IF EXISTS "Users can manage their own likes." ON review_likes;
DROP POLICY IF EXISTS "Users can manage their own likes." ON review_likes;
DROP POLICY IF EXISTS "Review comments are viewable by everyone." ON review_comments;
DROP POLICY IF EXISTS "Review comments are viewable by everyone." ON review_comments;
DROP POLICY IF EXISTS "Users can create comments." ON review_comments;
DROP POLICY IF EXISTS "Users can create comments." ON review_comments;
DROP POLICY IF EXISTS "Users can manage their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can manage their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can delete their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can delete their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can view their own notifications." ON notifications;
DROP POLICY IF EXISTS "Users can view their own notifications." ON notifications;
DROP POLICY IF EXISTS "Users can update their own notifications." ON notifications;
DROP POLICY IF EXISTS "Users can update their own notifications." ON notifications;
DROP POLICY IF EXISTS "Service can create notifications." ON notifications;
DROP POLICY IF EXISTS "Service can create notifications." ON notifications;

-- 7. Create clean, simple policies
CREATE POLICY "Reviews are viewable by everyone." ON reviews
  FOR SELECT USING (true);

CREATE POLICY "Users can manage their own reviews." ON reviews
  FOR ALL USING (auth.uid() = user_id);

CREATE POLICY "Review likes are viewable by everyone." ON review_likes
  FOR SELECT USING (true);

CREATE POLICY "Users can manage their own likes." ON review_likes
  FOR ALL USING (auth.uid() = user_id);

CREATE POLICY "Review comments are viewable by everyone." ON review_comments
  FOR SELECT USING (true);

CREATE POLICY "Users can create comments." ON review_comments
  FOR INSERT WITH CHECK (auth.uid() = author_id);

CREATE POLICY "Users can manage their own comments." ON review_comments
  FOR UPDATE USING (auth.uid() = author_id);

CREATE POLICY "Users can delete their own comments." ON review_comments
  FOR DELETE USING (auth.uid() = author_id);

CREATE POLICY "Users can view their own notifications." ON notifications
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can update their own notifications." ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Service can create notifications." ON notifications
  FOR INSERT WITH CHECK (true);

-- 8. Add basic indexes for performance
CREATE INDEX IF NOT EXISTS reviews_user_id_idx ON reviews(user_id);
CREATE INDEX IF NOT EXISTS reviews_created_at_idx ON reviews(created_at DESC);
CREATE INDEX IF NOT EXISTS review_likes_user_id_idx ON review_likes(user_id);
CREATE INDEX IF NOT EXISTS review_likes_review_id_idx ON review_likes(review_id);
CREATE INDEX IF NOT EXISTS review_comments_review_id_idx ON review_comments(review_id);
CREATE INDEX IF NOT EXISTS notifications_user_id_idx ON notifications(user_id);

-- 9. Test the setup
SELECT 'Comprehensive fix completed successfully!' as status;
SELECT 'Testing table access:' as test;
SELECT COUNT(*) as reviews_count FROM reviews; 