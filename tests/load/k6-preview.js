import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL || 'https://7294fc5f.khaled-finance.pages.dev';
const ASSETS = [
  '/',
  '/index.html',
  '/assets/index-BzNuWGKA.js',
  '/assets/index-D1AwqBgZ.css',
  '/assets/react-vendor-CfDz6BDZ.js',
  '/assets/supabase-DNRf-bvf.js',
];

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
    http_req_duration: ['p(95)<1500'],
  },
};

export default function () {
  const path = ASSETS[(__VU + __ITER) % ASSETS.length];
  const response = http.get(`${BASE}${path}`, {
    tags: { endpoint: path },
  });
  check(response, {
    'HTTP 200': (r) => r.status === 200,
    'response has body': (r) => !!r.body && r.body.length > 0,
  });
  sleep(1);
}
