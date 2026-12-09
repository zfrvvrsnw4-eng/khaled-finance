import http from 'k6/http';
import { check, fail, sleep } from 'k6';

const SUPABASE_URL = (__ENV.SUPABASE_URL || '').replace(/\/$/, '');
const ANON_KEY = __ENV.SUPABASE_ANON_KEY || '';
const EMAIL = __ENV.LOAD_TEST_EMAIL || '';
const PASSWORD = __ENV.LOAD_TEST_PASSWORD || '';

export const options = {
  stages: [
    { duration: '30s', target: 10 },
    { duration: '30s', target: 25 },
    { duration: '30s', target: 50 },
    { duration: '30s', target: 100 },
    { duration: '30s', target: 100 },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<2000'],
    checks: ['rate>0.99'],
  },
};

function headers(token) {
  return {
    apikey: ANON_KEY,
    Authorization: `Bearer ${token}`,
    Accept: 'application/json',
  };
}

function restUrl(path, params) {
  return `${SUPABASE_URL}/rest/v1/${path}?${params.toString()}`;
}

export function setup() {
  if (!SUPABASE_URL || !ANON_KEY || !EMAIL || !PASSWORD) {
    fail('Missing required GitHub Actions secrets for the development-only authenticated test.');
  }

  const login = http.post(
    `${SUPABASE_URL}/auth/v1/token?grant_type=password`,
    JSON.stringify({ email: EMAIL, password: PASSWORD }),
    { headers: { apikey: ANON_KEY, 'Content-Type': 'application/json' }, tags: { endpoint: 'auth_login_setup' } },
  );
  const loginOk = check(login, {
    'test account login succeeded': (r) => r.status === 200 && !!r.json('access_token'),
  });
  if (!loginOk) fail('Test account login failed; no load was sent to the database.');

  const token = login.json('access_token');
  const userId = login.json('user.id');
  if (!token || !userId) fail('Auth response did not include the expected user session.');

  // Preflight the four independent initial workspace reads before applying load.
  const now = new Date().toISOString();
  const initial = http.batch([
    ['GET', restUrl('platform_admins', new URLSearchParams({ select: 'user_id', user_id: `eq.${userId}` })), null, { headers: headers(token), tags: { endpoint: 'workspace_platform_admins' } }],
    ['GET', restUrl('subscription_plans', new URLSearchParams({ select: 'code,name,billing_interval,price_minor,currency,limits,features,active', price_minor: 'gt.0', order: 'price_minor.asc' })), null, { headers: headers(token), tags: { endpoint: 'workspace_subscription_plans' } }],
    ['GET', restUrl('organization_members', new URLSearchParams({ select: 'organization_id,role,status', user_id: `eq.${userId}`, status: 'eq.active' })), null, { headers: headers(token), tags: { endpoint: 'workspace_memberships' } }],
    ['GET', restUrl('organization_invitations', new URLSearchParams({ select: 'id,organization_id,invite_email,role,expires_at', accepted_at: 'is.null', revoked_at: 'is.null', expires_at: `gt.${now}` })), null, { headers: headers(token), tags: { endpoint: 'workspace_invitations' } }],
  ]);
  for (let i = 0; i < initial.length; i++) {
    if (initial[i].status < 200 || initial[i].status >= 300) {
      fail(`Initial workspace preflight failed (request ${i + 1}, HTTP ${initial[i].status}); no load test was started.`);
    }
  }

  const memberships = initial[2].json() || [];
  const organizationIds = [...new Set(memberships.map((row) => row.organization_id).filter(Boolean))];
  if (organizationIds.length === 0) {
    fail('The test account has no active organization. Create one on the Preview site before running this test.');
  }
  return { token, userId, organizationIds };
}

export default function (data) {
  const commonHeaders = headers(data.token);
  const organizationFilter = `in.(${data.organizationIds.join(',')})`;
  const now = new Date().toISOString();
  const requests = [
    ['GET', restUrl('platform_admins', new URLSearchParams({ select: 'user_id', user_id: `eq.${data.userId}` })), null, { headers: commonHeaders, tags: { endpoint: 'workspace_platform_admins' } }],
    ['GET', restUrl('subscription_plans', new URLSearchParams({ select: 'code,name,billing_interval,price_minor,currency,limits,features,active', price_minor: 'gt.0', order: 'price_minor.asc' })), null, { headers: commonHeaders, tags: { endpoint: 'workspace_subscription_plans' } }],
    ['GET', restUrl('organization_members', new URLSearchParams({ select: 'organization_id,role,status', user_id: `eq.${data.userId}`, status: 'eq.active' })), null, { headers: commonHeaders, tags: { endpoint: 'workspace_memberships' } }],
    ['GET', restUrl('organization_invitations', new URLSearchParams({ select: 'id,organization_id,invite_email,role,expires_at', accepted_at: 'is.null', revoked_at: 'is.null', expires_at: `gt.${now}` })), null, { headers: commonHeaders, tags: { endpoint: 'workspace_invitations' } }],
    ['GET', restUrl('organizations', new URLSearchParams({ select: 'id,legal_name,display_name,default_currency,timezone,created_at,status', id: organizationFilter })), null, { headers: commonHeaders, tags: { endpoint: 'workspace_organizations' } }],
    ['GET', restUrl('subscriptions', new URLSearchParams({ select: 'organization_id,status,trial_ends_at,current_period_end,subscription_plans(name,code,limits,features,billing_interval,price_minor)', organization_id: organizationFilter, order: 'created_at.desc,id.desc' })), null, { headers: commonHeaders, tags: { endpoint: 'workspace_subscriptions' } }],
  ];

  const responses = http.batch(requests);
  const ok = responses.every((r) => r.status >= 200 && r.status < 300);
  check(responses, {
    'all authenticated workspace reads returned 2xx': () => ok,
  });
  sleep(1);
}
