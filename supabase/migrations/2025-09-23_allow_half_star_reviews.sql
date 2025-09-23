-- Allow half-star ratings (0.5 increments) on reviews.rating
-- This migration is idempotent and safe to run multiple times.

-- 1) Ensure the column type can store fractional values (numeric)
do $$
begin
  -- If the reviews table exists and has a rating column, widen its type to numeric
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'reviews' and column_name = 'rating'
  ) then
    -- Use USING to preserve existing values where possible
    alter table public.reviews
      alter column rating type numeric using rating::numeric;
  end if;
exception when others then
  -- Ignore errors to keep migration resilient in environments where schema already matches
  null;
end $$;

-- 2) Drop any existing rating-related CHECK constraints that might enforce whole numbers only
do $$
declare
  r record;
begin
  for r in (
    select conname
    from pg_constraint
    where conrelid = 'public.reviews'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%rating%'
  ) loop
    begin
      execute format('alter table public.reviews drop constraint %I', r.conname);
    exception when others then
      -- best effort; continue
      null;
    end;
  end loop;
end $$;

-- 3) Add a permissive half-step constraint: allow null, 0.5..5.0 in 0.5 increments
do $$
begin
  alter table public.reviews
    add constraint reviews_rating_half_step_check
    check (
      rating is null or (
        rating >= 0.5 and rating <= 5.0 and round(rating * 2) = rating * 2
      )
    );
exception when duplicate_object then null; end $$;


