-- Add onboarding_step column
alter table profiles add column if not exists onboarding_step text null;

-- Backfill: mark existing users as completed
update profiles set onboarding_completed = true, onboarding_step = null where onboarding_completed is distinct from true;

-- RLS helpers (ensure current user can update own row)
-- Note: adjust if policies already exist; these are safe no-ops if present
-- Example policy (commented to avoid conflicts; enable if needed):
-- create policy if not exists "update_own_onboarding" on profiles
--   for update using (auth.uid() = id) with check (auth.uid() = id);


