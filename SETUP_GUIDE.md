# Snare Database Setup Guide

## Quick Setup Instructions

### 1. Create Supabase Project
1. Go to [supabase.com](https://supabase.com)
2. Create a new project
3. Note your project URL and anon key

### 2. Set Up Database
1. Go to your Supabase dashboard
2. Navigate to **SQL Editor**
3. Copy and paste the entire contents of `database_setup.sql`
4. Click **Run** to execute all the SQL commands

### 3. Configure Authentication
1. Go to **Authentication > Settings**
2. Enable **Email auth**
3. Configure any additional providers you want (Google, GitHub, etc.)

### 4. Set Up Storage
1. Go to **Storage**
2. Create a new bucket called `profile-images`
3. Set it to **Public** access
4. This will store user profile pictures

### 5. Enable Realtime (Optional)
1. Go to **Database > Replication**
2. Enable realtime for these tables:
   - `listening_history`
   - `direct_messages`
   - `friends`
   - `user_favorites`

### 6. Update Your App Configuration
1. Open `Snare/Config/AppConfig.swift`
2. Replace the placeholder values with your actual Supabase credentials:

```swift
struct AppConfig {
    static let shared = AppConfig()
    
    let supabaseUrl = "YOUR_SUPABASE_PROJECT_URL"
    let supabaseAnonKey = "YOUR_SUPABASE_ANON_KEY"
    let spotifyClientId = "YOUR_SPOTIFY_CLIENT_ID"
    let appleTeamId = "YOUR_APPLE_TEAM_ID"
    
    private init() {}
}
```

### 7. Test the Setup
1. Run your app
2. Try to sign up/sign in
3. Test adding favorites (songs, albums, artists)
4. Verify data appears in your Supabase dashboard

## What the SQL Script Does

The `database_setup.sql` script creates:

### Tables
- **profiles** - User profile data
- **music_platforms** - Available music platforms (Spotify, Apple Music)
- **platform_connections** - User connections to music platforms
- **songs** - Song information with platform IDs
- **listening_history** - User listening activity
- **user_favorites** - **NEW**: Unified favorites table
- **friends** - Friend relationships
- **conversations** - Direct message conversations
- **direct_messages** - Individual messages within conversations

### Security
- Row Level Security (RLS) policies for all tables
- Proper user isolation
- Secure access controls

### Performance
- Indexes for faster queries
- Optimized for common operations

### Automation
- Triggers for updating conversation timestamps
- Automatic profile creation for new users
- Platform connection timestamp updates

## Troubleshooting

### Common Issues

**"Permission denied" errors:**
- Make sure you're running the SQL as the postgres user
- Check that RLS policies are correctly configured

**"Table already exists" errors:**
- Drop existing tables first if you're re-running the script
- Or use `CREATE TABLE IF NOT EXISTS` instead

**Authentication issues:**
- Verify your Supabase URL and anon key are correct
- Check that email auth is enabled in your project

**Storage issues:**
- Make sure the `profile-images` bucket exists and is public
- Check bucket policies if uploads fail

### Verification Commands

Run these in the SQL Editor to verify your setup:

```sql
-- Check if tables exist
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;

-- Check RLS policies
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual 
FROM pg_policies 
WHERE schemaname = 'public';

-- Check if music platforms were inserted
SELECT * FROM music_platforms;
```

## Next Steps

After setting up the database:

1. **Customize the UI** to match your brand identity.
2. **Add more music platforms** by implementing new `MusicPlatformService` concrete classes.
3. **Expand the social features** with group chats or a public feed.
4. **Implement push notifications** for new messages or friend requests.

## Support

If you encounter issues:
1. Check the Supabase logs in your dashboard
2. Verify all SQL commands executed successfully
3. Test with a simple query to ensure connectivity
4. Check the `IMPLEMENTATION_SUMMARY.md` for detailed information 