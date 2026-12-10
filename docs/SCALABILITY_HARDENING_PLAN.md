# Mizan Doc scalability and resilience plan

This branch stages low-risk resilience work without changing production data or deploying to production.

## Applied in this phase
- Bounded retry for transient Supabase Data API GET requests only (429/502/503/504 and network failures).
- Per-tab circuit breaker to pause repeated read traffic briefly during an outage.
- Financial writes are never automatically retried by this wrapper.
- No browser cache is introduced for financial API responses, avoiding stale balances, receipts, or installment states.
- Existing database indexes, tenant scoping, RLS, and request-id/idempotency protections are retained.

## Platform capabilities already in use
- Cloudflare Pages provides the CDN delivery path for static build assets.
- Existing Supabase/Postgres indexes support tenant-scoped queries.
- Existing request-id/idempotency controls protect sensitive write workflows.
- The application is a modular React client with Supabase Edge Functions for selected backend workflows; it is not a microservices deployment.

## Next phases (require separate tests/configuration)
1. Rate limiting: assess Supabase Auth and invitation endpoint controls. The app's browser currently calls Supabase directly, so a Cloudflare zone rule on mizandoc.site would not rate-limit those Supabase API calls; do not deploy a misleading rule on the static-site hostname.
2. Observability: extend the new privacy-safe client signals with backend error/latency dashboards and operational alert thresholds.
3. Background queues: use a durable queue only for asynchronous notifications/webhooks where delivery semantics and replay handling are defined. The isolated development database currently does not have pgmq or pg_cron installed; do not introduce a new queue backend until the delivery flow and operating cost are chosen.
4. Backup and restore: verify a recoverable backup/export and a restore drill before onboarding live financial customers.
5. Capacity: repeat authenticated workspace load tests against the isolated development project with controlled test accounts and credentials.
6. Connection pooling/HA/read replicas: evaluate from measured database connection and query pressure; availability and cost depend on the Supabase plan.
7. Sharding, consistent hashing, and eventual consistency: intentionally deferred until measured scale requires distributed data partitioning. They are not safe blanket additions to a transactional accounting system.

## Safety rules
- Never cache financial reads without explicit invalidation and tenant-aware keys.
- Never retry non-idempotent financial writes automatically.
- Never run load tests against production.
- Never remove indexes based only on an "unused index" advisor; low-frequency accounting and foreign-key paths may still need them.
- All database migrations must be reviewed and tested on development before production.
