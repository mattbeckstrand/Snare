CREATE TABLE IF NOT EXISTS public.user_reports (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    created_at timestamp with time zone NOT NULL DEFAULT now(),
    reported_by_user_id uuid NOT NULL,
    reported_user_id uuid NOT NULL,
    reason text NOT NULL,
    comments text,
    status text NOT NULL DEFAULT 'pending',
    CONSTRAINT user_reports_pkey PRIMARY KEY (id),
    CONSTRAINT user_reports_reported_by_user_id_fkey FOREIGN KEY (reported_by_user_id) REFERENCES profiles(id) ON DELETE CASCADE,
    CONSTRAINT user_reports_reported_user_id_fkey FOREIGN KEY (reported_user_id) REFERENCES profiles(id) ON DELETE CASCADE
);

-- RLS Policies
ALTER TABLE public.user_reports ENABLE ROW LEVEL SECURITY;

-- Allow users to insert their own reports
CREATE POLICY "Allow authenticated users to create reports"
ON public.user_reports
FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = reported_by_user_id);

-- Allow admins to view all reports
CREATE POLICY "Allow admins to view all reports"
ON public.user_reports
FOR SELECT
TO authenticated
USING (
  (SELECT is_admin FROM public.profiles WHERE id = auth.uid()) = true
);

-- Allow admins to update reports (e.g., change status)
CREATE POLICY "Allow admins to update reports"
ON public.user_reports
FOR UPDATE
TO authenticated
USING (
  (SELECT is_admin FROM public.profiles WHERE id = auth.uid()) = true
)
WITH CHECK (
  (SELECT is_admin FROM public.profiles WHERE id = auth.uid()) = true
);

-- Allow admins to delete reports
CREATE POLICY "Allow admins to delete reports"
ON public.user_reports
FOR DELETE
TO authenticated
USING (
  (SELECT is_admin FROM public.profiles WHERE id = auth.uid()) = true
);
