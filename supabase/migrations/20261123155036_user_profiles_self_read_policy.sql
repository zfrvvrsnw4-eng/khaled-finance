begin;

-- Allow an authenticated user to read only their own profile.
-- The role column remains protected by the existing protect_user_profile_role trigger.
DROP POLICY IF EXISTS user_profiles_select_self ON public.user_profiles;
CREATE POLICY user_profiles_select_self
ON public.user_profiles
FOR SELECT
TO authenticated
USING (user_id = (SELECT auth.uid()));

REVOKE ALL ON TABLE public.user_profiles FROM anon;
GRANT SELECT ON TABLE public.user_profiles TO authenticated;

commit;
