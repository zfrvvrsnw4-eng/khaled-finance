# Mizan Doc — Approved Product Scope

Last updated: 2026-12-01
Branch: `commercial-v2`

## Product direction

Mizan Doc is an accounting and financial-management platform. It is not a general trading, inventory, procurement, or retail-sales system.

## Included modules

- Chart of accounts, cash and bank accounts.
- Financial transactions and journal entries.
- Projects, project costs, and financial reporting.
- Investors, agreements, capital movements, profit/loss allocation, and settlements.
- Project closure and owner/investor payout workflows.
- Real-estate project management, including units, reservations, unit contracts/sales, buyer collections, refunds, installments, project costs, and related financial reports.
- Organization membership, role-based permissions, audit history, subscriptions, and tenant isolation.

## Explicitly excluded

- Commercial product catalog and product categories.
- Warehouses and general stock/inventory balances.
- Stock movement and stock-count workflows.
- General commercial procurement and purchase orders.
- General trading sales, invoices, and retail order management.
- Standalone supplier/customer management for a trading business.

Real-estate unit contracts, reservations, collections, refunds, and installments are retained. They are part of real-estate project finance and must not be confused with general commercial trading sales.

## Data and API handling

- Removing a feature from the product does not authorize deleting its historical tables or records.
- The commercial inventory tables are retained for historical preservation but client-role table privileges and the stock movement RPC are revoked in Development.
- The shared `people` table remains available because it supports investors and real-estate buyers as well as other financial relationships.
- Any later physical deletion of retired commercial schema requires a separate dependency review, backup, and explicit approval.

## Release boundaries

- Development work is performed on `commercial-v2` and the isolated Development Supabase project.
- Do not merge to `main`, modify Production, or connect `mizandoc.site` until the release candidate passes security, tenant-isolation, backup/restore, and browser acceptance tests and the user explicitly approves release.
