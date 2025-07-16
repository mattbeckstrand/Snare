-- Fix platform_connections RLS policy to allow viewing friends' platform connections
-- This allows users to see which music platforms their friends have connected

-- Drop the existing restrictive policy
DROP POLICY IF EXISTS "Users can view their own platform connections." ON platform_connections;

-- Create a new policy that allows viewing platform connections for:
-- 1. Your own platform connections
-- 2. Platform connections of users you follow
-- 3. Platform connections of public profiles
CREATE POLICY "Users can view platform connections of followed users and public profiles." ON platform_connections
  FOR SELECT USING (
    -- Your own platform connections
    auth.uid() = user_id
    OR
    -- Platform connections of users you follow
    EXISTS (
      SELECT 1 FROM user_relationships 
      WHERE follower_id = auth.uid() 
      AND following_id = platform_connections.user_id 
      AND status = 'following'
    )
    OR
    -- Platform connections of public profiles (not private)
    EXISTS (
      SELECT 1 FROM profiles 
      WHERE profiles.id = platform_connections.user_id 
      AND (profiles.privacy_settings->>'is_private_account')::boolean = false
    )
  ); 