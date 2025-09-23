-- Migration: scenario rules via triggers (owner submit, votes limits, self-vote prevention)
-- Date: 2025-09-22

-- 1) Prevent owner from submitting to their own user scenario; block after expiry for any scenario
CREATE OR REPLACE FUNCTION public.enforce_scenario_submission_rules()
RETURNS TRIGGER AS $$
DECLARE
  sc RECORD;
BEGIN
  SELECT id, type, owner_id, expires_at INTO sc FROM public.scenarios WHERE id = NEW.scenario_id;

  IF sc IS NULL THEN
    RAISE EXCEPTION 'Scenario % not found', NEW.scenario_id;
  END IF;

  -- Block submissions after expiry for all scenarios
  IF NOW() >= sc.expires_at THEN
    RAISE EXCEPTION 'Submission period has ended for this scenario';
  END IF;

  -- Block owner submissions for user scenarios
  IF sc.type = 'user' AND sc.owner_id = NEW.user_id THEN
    RAISE EXCEPTION 'Owner cannot submit to their own scenario';
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_enforce_submission_rules ON public.scenario_submissions;
CREATE TRIGGER trg_enforce_submission_rules
BEFORE INSERT ON public.scenario_submissions
FOR EACH ROW EXECUTE FUNCTION public.enforce_scenario_submission_rules();

-- 2) Voting rules: block on user scenarios, prevent self-votes, limit to 2 votes per user/scenario, block after expiry
CREATE OR REPLACE FUNCTION public.enforce_scenario_vote_rules()
RETURNS TRIGGER AS $$
DECLARE
  sc RECORD;
  sub RECORD;
  vote_count INT;
BEGIN
  SELECT id, type, expires_at INTO sc FROM public.scenarios WHERE id = NEW.scenario_id;
  IF sc IS NULL THEN
    RAISE EXCEPTION 'Scenario % not found', NEW.scenario_id;
  END IF;

  -- Block votes on user scenarios
  IF sc.type = 'user' THEN
    RAISE EXCEPTION 'Voting is not allowed on user-owned scenarios';
  END IF;

  -- Block after expiry
  IF NOW() >= sc.expires_at THEN
    RAISE EXCEPTION 'Voting period has ended for this scenario';
  END IF;

  -- Prevent self-vote: find submission owner
  SELECT user_id INTO sub FROM public.scenario_submissions WHERE id = NEW.submission_id;
  IF sub IS NULL THEN
    RAISE EXCEPTION 'Submission % not found', NEW.submission_id;
  END IF;
  IF sub.user_id = NEW.user_id THEN
    RAISE EXCEPTION 'You cannot vote for your own submission';
  END IF;

  -- Enforce max 2 votes per user/scenario
  SELECT COUNT(*)::INT INTO vote_count
  FROM public.scenario_votes v
  WHERE v.scenario_id = NEW.scenario_id AND v.user_id = NEW.user_id;

  IF vote_count >= 2 THEN
    RAISE EXCEPTION 'You can only cast up to 2 votes per scenario';
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_enforce_vote_rules ON public.scenario_votes;
CREATE TRIGGER trg_enforce_vote_rules
BEFORE INSERT ON public.scenario_votes
FOR EACH ROW EXECUTE FUNCTION public.enforce_scenario_vote_rules();


