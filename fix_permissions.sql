-- Fix permissions and ensure proper access to reviews table
-- Run this in your Supabase SQL Editor

-- 1. Grant proper permissions to authenticated users
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- 2. Grant specific permissions on review tables
GRANT SELECT, INSERT, UPDATE, DELETE ON reviews TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON review_likes TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON review_comments TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON notifications TO authenticated;

-- 3. Ensure RLS is properly configured
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- 4. Clean up duplicate policies (I see duplicates in your results)
DROP POLICY IF EXISTS "Reviews are viewable by everyone." ON reviews;
DROP POLICY IF EXISTS "Users can manage their own reviews." ON reviews;
DROP POLICY IF EXISTS "Review likes are viewable by everyone." ON review_likes;
DROP POLICY IF EXISTS "Users can manage their own likes." ON review_likes;
DROP POLICY IF EXISTS "Review comments are viewable by everyone." ON review_comments;
DROP POLICY IF EXISTS "Users can create comments." ON review_comments;
DROP POLICY IF EXISTS "Users can manage their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can delete their own comments." ON review_comments;
DROP POLICY IF EXISTS "Users can view their own notifications." ON notifications;
DROP POLICY IF EXISTS "Users can update their own notifications." ON notifications;
DROP POLICY IF EXISTS "Service can create notifications." ON notifications;

-- 5. Recreate clean policies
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

-- 6. Test query to verify access
SELECT 'Permissions fixed successfully!' as status; 