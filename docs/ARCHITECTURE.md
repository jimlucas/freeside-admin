# Architecture

Apache HTTPS reverse proxy -> single-process Mojolicious daemon -> native FS Perl modules -> existing PostgreSQL database. Legacy interface remains operational. No duplicated billing or provisioning workers. Target Freeside 3.93; dated October 2025 custom build is initial test environment (exact revision unconfirmed). Keep route handlers, authentication, domain operations and serialization separate as complexity grows. Recheck native employee rights and agent scope per request. Current sessions are in memory; Basic credentials remain independent. Read-only transaction guard is not a substitute for database privileges. Tests must cover cross-agent access and concurrent identities before production.

## Upstream compatibility baseline
The authoritative source is [jimlucas/Freeside, FREESIDE_3_BRANCH](https://github.com/jimlucas/Freeside/tree/FREESIDE_3_BRANCH), not master (5.0). Target Freeside 3.93; installed custom build may differ from branch tip. Contact ownership is direct via contact.custnum; use cust_main->cust_contact and contact methods. Invoice recipient is inferred from configured invoice email destinations; independent message recipient flags are unavailable in this model. Runtime regression testing pending.

## Reports branch

The native report catalog and result engine are separate from customer workspace handlers. Catalog visibility and report execution share one server-side allowlist evaluated against the current FS employee and config, with typed filters and bound values. The existing session/read-only database gate protects all routes. The report UI is a separate script sharing existing theme and rendering utilities; native result pages do not embed legacy Mason or execute arbitrary legacy URLs. See administrator/REPORTS.md for partial implementation, remaining parity and verification.
