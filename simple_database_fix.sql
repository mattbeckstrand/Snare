-- Simple database fix for review system
-- Run this in your Supabase SQL Editor

-- 1. Enable RLS on tables (this is often the main issue)
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- 2. Create basic policies for reviews
DROP POLICY IF EXISTS "Reviews are viewable by everyone." ON reviews;
CREATE POLICY "Reviews are viewable by everyone." ON reviews
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can manage their own reviews." ON reviews;
CREATE POLICY "Users can manage their own reviews." ON reviews
  FOR ALL USING (auth.uid() = user_id);

-- 3. Create basic policies for review_likes
DROP POLICY IF EXISTS "Review likes are viewable by everyone." ON review_likes;
CREATE POLICY "Review likes are viewable by everyone." ON review_likes
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can manage their own likes." ON review_likes;
CREATE POLICY "Users can manage their own likes." ON review_likes
  FOR ALL USING (auth.uid() = user_id);

-- 4. Create basic policies for review_comments
DROP POLICY IF EXISTS "Review comments are viewable by everyone." ON review_comments;
CREATE POLICY "Review comments are viewable by everyone." ON review_comments
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can create comments." ON review_comments;
CREATE POLICY "Users can create comments." ON review_comments
  FOR INSERT WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Users can manage their own comments." ON review_comments;
CREATE POLICY "Users can manage their own comments." ON review_comments
  FOR UPDATE USING (auth.uid() = author_id);

DROP POLICY IF EXISTS "Users can delete their own comments." ON review_comments;
CREATE POLICY "Users can delete their own comments." ON review_comments
  FOR DELETE USING (auth.uid() = author_id);

-- 5. Create basic policies for notifications
DROP POLICY IF EXISTS "Users can view their own notifications." ON notifications;
CREATE POLICY "Users can view their own notifications." ON notifications
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own notifications." ON notifications;
CREATE POLICY "Users can update their own notifications." ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Service can create notifications." ON notifications;
CREATE POLICY "Service can create notifications." ON notifications
  FOR INSERT WITH CHECK (true);

-- 6. Add basic indexes (these should work)
CREATE INDEX IF NOT EXISTS reviews_user_id_idx ON reviews(user_id);
CREATE INDEX IF NOT EXISTS reviews_created_at_idx ON reviews(created_at DESC);
CREATE INDEX IF NOT EXISTS review_likes_user_id_idx ON review_likes(user_id);
CREATE INDEX IF NOT EXISTS review_likes_review_id_idx ON review_likes(review_id);
CREATE INDEX IF NOT EXISTS review_comments_review_id_idx ON review_comments(review_id);
CREATE INDEX IF NOT EXISTS notifications_user_id_idx ON notifications(user_id);

-- Success message
SELECT 'Simple database fix completed successfully!' as status; 