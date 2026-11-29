-- All commercial subscription tiers are limited to three users.
update public.subscription_plans
set limits = jsonb_set(coalesce(limits, '{}'::jsonb), '{users}', '3'::jsonb, true)
where code in (
  'starter_monthly','professional_monthly','business_monthly',
  'starter_yearly','professional_yearly','business_yearly'
);
