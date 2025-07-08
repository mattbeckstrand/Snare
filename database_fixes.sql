-- Database fixes for existing schema
-- Run this in your Supabase SQL Editor to fix the review system

-- 1. Add missing unique constraint for reviews table (only if it doesn't exist)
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

-- 2. Add missing indexes for better performance
CREATE INDEX IF NOT EXISTS reviews_user_id_idx ON reviews(user_id);
CREATE INDEX IF NOT EXISTS reviews_item_type_idx ON reviews(item_type);
CREATE INDEX IF NOT EXISTS reviews_user_item_idx ON reviews(user_id, item_type);
CREATE INDEX IF NOT EXISTS reviews_created_at_idx ON reviews(created_at DESC);

-- 3. Add missing indexes for review_likes
CREATE INDEX IF NOT EXISTS review_likes_user_id_idx ON review_likes(user_id);
CREATE INDEX IF NOT EXISTS review_likes_review_id_idx ON review_likes(review_id);
CREATE INDEX IF NOT EXISTS review_likes_created_at_idx ON review_likes(created_at DESC);

-- 4. Add missing indexes for review_comments
CREATE INDEX IF NOT EXISTS review_comments_review_id_idx ON review_comments(review_id);
CREATE INDEX IF NOT EXISTS review_comments_author_id_idx ON review_comments(author_id);
CREATE INDEX IF NOT EXISTS review_comments_created_at_idx ON review_comments(created_at DESC);

-- 5. Add missing indexes for notifications
CREATE INDEX IF NOT EXISTS notifications_user_id_idx ON notifications(user_id);
CREATE INDEX IF NOT EXISTS notifications_created_at_idx ON notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS notifications_is_read_idx ON notifications(is_read);
CREATE INDEX IF NOT EXISTS notifications_expires_at_idx ON notifications(expires_at);

-- 6. Enable Row Level Security on all tables if not already enabled
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE review_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- 7. Drop existing policies and recreate them to ensure they're correct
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

-- 8. Create correct policies for reviews
CREATE POLICY "Reviews are viewable by everyone." ON reviews
  FOR SELECT USING (true);

CREATE POLICY "Users can manage their own reviews." ON reviews
  FOR ALL USING (auth.uid() = user_id);

-- 9. Create correct policies for review_likes
CREATE POLICY "Review likes are viewable by everyone." ON review_likes
  FOR SELECT USING (true);

CREATE POLICY "Users can manage their own likes." ON review_likes
  FOR ALL USING (auth.uid() = user_id);

-- 10. Create correct policies for review_comments
CREATE POLICY "Review comments are viewable by everyone." ON review_comments
  FOR SELECT USING (true);

CREATE POLICY "Users can create comments." ON review_comments
  FOR INSERT WITH CHECK (auth.uid() = author_id);

CREATE POLICY "Users can manage their own comments." ON review_comments
  FOR UPDATE USING (auth.uid() = author_id);

CREATE POLICY "Users can delete their own comments." ON review_comments
  FOR DELETE USING (auth.uid() = author_id);

-- 11. Create correct policies for notifications
CREATE POLICY "Users can view their own notifications." ON notifications
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can update their own notifications." ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

CREATE POLICY "Service can create notifications." ON notifications
  FOR INSERT WITH CHECK (true);

-- 12. Add unique constraint for review_likes if missing
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.table_constraints 
        WHERE constraint_name = 'review_likes_unique_user_review' 
        AND table_name = 'review_likes'
    ) THEN
        ALTER TABLE review_likes 
        ADD CONSTRAINT review_likes_unique_user_review 
        UNIQUE (user_id, review_id);
    END IF;
END $$;

-- Success message
SELECT 'Database fixes completed successfully!' as status; 