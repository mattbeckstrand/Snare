-- Scenario Tables for Daily Music Game Feature
-- Run this in your Supabase SQL editor to create the required tables

-- 1. Scenarios table - stores daily scenarios
CREATE TABLE scenarios (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    is_active BOOLEAN DEFAULT true,
    results_notified_at TIMESTAMP WITH TIME ZONE NULL,
    
    -- Indexes for performance
    CONSTRAINT scenarios_title_check CHECK (char_length(title) > 0),
    CONSTRAINT scenarios_description_check CHECK (char_length(description) > 0)
);

CREATE INDEX idx_scenarios_active_expires ON scenarios (is_active, expires_at DESC);
CREATE INDEX IF NOT EXISTS idx_scenarios_results_notified ON scenarios (is_active, expires_at DESC, results_notified_at);

-- 2. Scenario submissions table - user song submissions
CREATE TABLE scenario_submissions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    scenario_id UUID NOT NULL REFERENCES scenarios(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    song_id UUID NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    -- Ensure one submission per user per scenario
    UNIQUE(scenario_id, user_id)
);

-- Indexes for performance
CREATE INDEX idx_scenario_submissions_scenario ON scenario_submissions (scenario_id, created_at);
CREATE INDEX idx_scenario_submissions_user ON scenario_submissions (user_id, created_at);

-- 3. Scenario votes table - user votes on submissions
CREATE TABLE scenario_votes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    scenario_id UUID NOT NULL REFERENCES scenarios(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    submission_id UUID NOT NULL REFERENCES scenario_submissions(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    -- Ensure user can't vote for the same submission twice
    UNIQUE(scenario_id, user_id, submission_id)
);

-- Indexes for performance
CREATE INDEX idx_scenario_votes_scenario ON scenario_votes (scenario_id);
CREATE INDEX idx_scenario_votes_submission ON scenario_votes (submission_id);

-- 4. Scenario playlists table - generated playlists from results
CREATE TABLE scenario_playlists (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    scenario_id UUID NOT NULL REFERENCES scenarios(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    song_ids JSONB NOT NULL, -- Array of song UUIDs in ranking order
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    -- One playlist per scenario
    UNIQUE(scenario_id)
);

-- Index for finding playlists
CREATE INDEX idx_scenario_playlists_scenario ON scenario_playlists (scenario_id);

-- Enable Row Level Security (RLS)
ALTER TABLE scenarios ENABLE ROW LEVEL SECURITY;
ALTER TABLE scenario_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE scenario_votes ENABLE ROW LEVEL SECURITY;
ALTER TABLE scenario_playlists ENABLE ROW LEVEL SECURITY;

-- RLS Policies

-- Scenarios: Everyone can read active scenarios AND recently expired (last 3 days)
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'scenarios' AND policyname = 'Anyone can view active scenarios'
    ) THEN
        EXECUTE 'DROP POLICY "Anyone can view active scenarios" ON public.scenarios';
    END IF;
END $$;

CREATE POLICY "Anyone can view recent scenarios" ON scenarios
    FOR SELECT USING (
        (is_active = true AND expires_at > NOW())
        OR (expires_at <= NOW() AND expires_at > NOW() - INTERVAL '3 days')
    );

-- Scenario submissions: Users can read all, but only insert their own
CREATE POLICY "Anyone can view scenario submissions" ON scenario_submissions
    FOR SELECT USING (true);

CREATE POLICY "Users can insert their own submissions" ON scenario_submissions
    FOR INSERT WITH CHECK (auth.uid()::text = user_id::text);

-- Scenario votes: Users can read all, but only insert/update their own
CREATE POLICY "Anyone can view scenario votes" ON scenario_votes
    FOR SELECT USING (true);

CREATE POLICY "Users can manage their own votes" ON scenario_votes
    FOR ALL USING (auth.uid()::text = user_id::text);

-- Scenario playlists: Everyone can read
CREATE POLICY "Anyone can view scenario playlists" ON scenario_playlists
    FOR SELECT USING (true);

-- Functions for common queries

-- Function to get submission count for a scenario
CREATE OR REPLACE FUNCTION get_scenario_submission_count(scenario_uuid UUID)
RETURNS INTEGER AS $$
BEGIN
    RETURN (SELECT COUNT(*)::INTEGER FROM scenario_submissions WHERE scenario_id = scenario_uuid);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to get vote count for a submission
CREATE OR REPLACE FUNCTION get_submission_vote_count(submission_uuid UUID)
RETURNS INTEGER AS $$
BEGIN
    RETURN (SELECT COUNT(*)::INTEGER FROM scenario_votes WHERE submission_id = submission_uuid);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to check if user has submitted to scenario
CREATE OR REPLACE FUNCTION user_has_submitted(scenario_uuid UUID, user_uuid UUID)
RETURNS BOOLEAN AS $$
BEGIN
    RETURN EXISTS(
        SELECT 1 FROM scenario_submissions 
        WHERE scenario_id = scenario_uuid AND user_id = user_uuid
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to get scenario results with rankings
CREATE OR REPLACE FUNCTION get_scenario_results(scenario_uuid UUID)
RETURNS TABLE (
    song_id UUID,
    song_title TEXT,
    song_artist TEXT,
    vote_count BIGINT,
    rank BIGINT
) AS $$
BEGIN
    RETURN QUERY
    WITH vote_counts AS (
        SELECT 
            s.song_id,
            COUNT(v.id) as votes
        FROM scenario_submissions s
        LEFT JOIN scenario_votes v ON s.id = v.submission_id
        WHERE s.scenario_id = scenario_uuid
        GROUP BY s.song_id
    ),
    song_info AS (
        SELECT 
            vc.song_id,
            vc.votes,
            songs.title,
            songs.artist
        FROM vote_counts vc
        JOIN songs ON songs.id = vc.song_id
    )
    SELECT 
        si.song_id,
        si.title,
        si.artist,
        si.votes,
        RANK() OVER (ORDER BY si.votes DESC, si.title ASC) as rank
    FROM song_info si
    ORDER BY rank ASC;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Insert a sample scenario for testing (expires in 24 hours)
INSERT INTO scenarios (title, description, expires_at) VALUES (
    'Road Trip Anthem',
    'You''re driving cross-country with your best friends. The sun is setting, windows are down, and you need the perfect song to capture this moment of freedom.',
    NOW() + INTERVAL '24 hours'
);

-- Grant necessary permissions
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON scenarios TO anon, authenticated;
GRANT SELECT ON scenario_submissions TO anon, authenticated;
GRANT SELECT ON scenario_votes TO anon, authenticated;
GRANT SELECT ON scenario_playlists TO anon, authenticated;
GRANT INSERT ON scenario_submissions TO authenticated;
GRANT INSERT, UPDATE, DELETE ON scenario_votes TO authenticated;

-- Grant execute permissions on functions
GRANT EXECUTE ON FUNCTION get_scenario_submission_count(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION get_submission_vote_count(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION user_has_submitted(UUID, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION get_scenario_results(UUID) TO anon, authenticated;
