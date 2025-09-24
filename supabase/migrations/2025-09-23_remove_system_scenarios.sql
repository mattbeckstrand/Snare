-- Migration: Remove system scenario support and only allow user scenarios
-- Date: 2025-09-23

-- Update the type constraint to only allow 'user' scenarios
DO $$
BEGIN
  -- Drop the existing constraint if it exists
  IF EXISTS (
    SELECT 1 FROM information_schema.check_constraints 
    WHERE constraint_name = 'scenarios_type_check'
  ) THEN
    ALTER TABLE public.scenarios DROP CONSTRAINT scenarios_type_check;
  END IF;
  
  -- Add new constraint that only allows 'user' type
  ALTER TABLE public.scenarios
    ADD CONSTRAINT scenarios_type_check CHECK (type = 'user');
END $$;

-- Set default type to 'user' and make sure all existing scenarios are user type
ALTER TABLE public.scenarios
  ALTER COLUMN type SET DEFAULT 'user';

-- Update any existing system scenarios to user type (if any exist)
UPDATE public.scenarios 
SET type = 'user' 
WHERE type = 'system';

-- Remove voting restrictions on user scenarios since we now allow voting on all scenarios
-- This is handled in the application code, but we can remove the trigger restriction too

-- Update the voting trigger to remove the user scenario restriction
CREATE OR REPLACE FUNCTION public.validate_scenario_vote()
RETURNS TRIGGER AS $$
BEGIN
  -- Only check if scenario has ended (remove user scenario restriction)
  IF EXISTS (
    SELECT 1 FROM public.scenarios 
    WHERE id = NEW.scenario_id 
    AND expires_at <= NOW()
  ) THEN
    RAISE EXCEPTION 'Cannot vote on expired scenario';
  END IF;
  
  -- Prevent self-voting (user cannot vote for their own submission)
  IF EXISTS (
    SELECT 1 FROM public.scenario_submissions 
    WHERE id = NEW.submission_id 
    AND user_id = NEW.user_id
  ) THEN
    RAISE EXCEPTION 'Cannot vote for your own submission';
  END IF;
  
  -- Limit to 2 votes per user per scenario
  IF (
    SELECT COUNT(*) FROM public.scenario_votes 
    WHERE scenario_id = NEW.scenario_id 
    AND user_id = NEW.user_id
  ) >= 2 THEN
    RAISE EXCEPTION 'Maximum 2 votes per scenario';
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;
