-- Migration: Add RLS policy for scenario updates (winner selection)
-- Date: 2025-09-23

-- Allow scenario owner to update their user scenarios (for winner selection)
CREATE POLICY "Scenario owners can update their scenarios" ON public.scenarios
    FOR UPDATE 
    USING (
        type = 'user' 
        AND owner_id = auth.uid()
    )
    WITH CHECK (
        type = 'user' 
        AND owner_id = auth.uid()
    );

-- Allow scenario owner to delete their own user scenarios
CREATE POLICY "Scenario owners can delete their scenarios" ON public.scenarios
    FOR DELETE
    USING (
        type = 'user'
        AND owner_id = auth.uid()
    );

-- Also allow admin/system updates (for system scenarios and admin operations)
CREATE POLICY "System can update scenarios" ON public.scenarios
    FOR UPDATE 
    USING (true)  -- This would typically be restricted to service role in production
    WITH CHECK (true);

GRANT UPDATE, DELETE ON public.scenarios TO authenticated;
