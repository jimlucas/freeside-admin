# Changelog

## 0.2.4 (development)
- Dedicated advanced customer search: identity, contact, current billing/service address, status and agent filters; exact/partial/prefix matching, sorting and pagination. Read-only, scoped SQL. Smart/fuzzy remain in quick search pending field-specific implementation. Runtime acceptance pending.


## 0.2.3 (development)
- Customer search acceptance: 13 passed (number, first/last/full/reversed name, company, partial, fuzzy, nickname, phone, email, deduplication); pagination N/A; legacy result equivalence passed after user clarification. Street address failed but user accepts deferral to Advanced Customer Search, consistent with local legacy quick search.
- Fixed session restoration after browser refresh (c633f609).
- Development server acceptance: all ten session persistence tests passed, including profile access, light/dark theme persistence, customer navigation, and logout/access revocation.
- Employee settings in header; theme and logout in profile.
- Separate administrator and employee manuals.
- Initial native customer search.

## 0.2.2
- Profile and revocable application sessions. User confirmed login/logout and profile work.
## 0.2.1
- Apache/native authentication, read-only transaction guard. User confirmed disabled employee rejection and View customer enforcement after correcting group membership.
## 0.2.0
- Live read-only dashboard, customers, packages and services.
## 0.1.0
- Static frontend prototype.

Quick-search acceptance concluded: 13 passed, street address deferred to v0.2.4, pagination not tested, zero outstanding observed functional failures. User approved the proposed advanced search direction.

## 0.2.5 (development)
- Move status and agent filters above identification; retain matching method below addresses. Sort advanced results by clickable column headers, ascending/descending across the full result set. Move page size beside pagination. Runtime testing pending.

## 0.2.6 (development)
- Tabbed customer workspace with on-demand overview, contacts, locations and notes. Billing and default service addresses side by side; additional enabled locations separate; disabled locations opt-in. Native Freeside record methods; notes rendered as text. Existing package/service summaries retained; billing/history placeholders. Runtime acceptance pending.

## Upstream compatibility baseline
The authoritative source is [jimlucas/Freeside, FREESIDE_3_BRANCH](https://github.com/jimlucas/Freeside/tree/FREESIDE_3_BRANCH), not master (5.0). Target Freeside 3.93; installed custom build may differ from branch tip. Contact ownership is direct via contact.custnum; use cust_main->cust_contact and contact methods. Invoice recipient is inferred from configured invoice email destinations; independent message recipient flags are unavailable in this model. Runtime regression testing pending.

### 0.2.6 acceptance and refinements (2026-12-06)
User acceptance: Overview 6 pass; Contacts 5 pass, 1 N/A; Locations 9 pass; Notes 4 pass, 1 N/A; General 4 pass, 1 design issue (separate Packages/Services tabs). Total 28 pass, 2 N/A, 1 design correction. Consolidated services beneath packages; legacy services route maps to packages. CKEditor note HTML rendered using inert parsing and strict DOM reconstruction, restricted CSS, no external dependencies; account comments remain plain text as in legacy. Retest pending.

## 0.2.7 (development)
- Supplemental v0.2.6 acceptance: 18 passed, 1 failed (paragraphs and line breaks). User confirmed that inherited `white-space: pre-wrap` caused duplicate line breaks and displaced list markers; a browser override to `normal` resolved both.
- Render rich customer notes with normal HTML whitespace, retaining `pre-wrap` for text-only notes and account comments. HTML sanitization, stored notes, packages and services are unchanged. Targeted runtime regression acceptance pending.

## 0.2.8 (development)
- Packages now display configured service definitions, including those not yet provisioned, and native service labels/IDs beneath their definitions. Show provisioned, allowed and remaining counts, scaled by customer package quantity and including linked service add-ons. Retain existing services no longer configured and show over-allowance conditions; cancelled packages are not provisionable. Read-only; no note, schema, or authorization changes. Runtime acceptance pending.

## 0.2.9 (development)
- Packages default to all non-cancelled packages plus cancellations within six calendar months, with a toggle for older cancelled records. Active recurring packages first, other non-cancelled recurring packages next, cancelled recurring packages next, and one-time packages last. Compact two-column package/service layout with (provisioned/allowed), service definition, associated instances, and disabled Add/Edit/Delete placeholders. No write endpoints or note changes. Runtime acceptance pending.

## 0.2.10 (development)
- Honor native employee show_pkgnum (optional package number before the name) and global cust_pkg-group_by_location (location headers with packages beneath, or per-package service addresses when disabled). Status right-aligned on the package heading. Address lookup is restricted to the scoped customer's locations; no assignment falls back to the customer's default shipping then billing location if present. Preserve six-month cancellation filtering and package order within each location. Read-only; runtime acceptance pending.

## 0.2.11 (development)
- Grouped package location headers now use a single-line native address label, optional configured site ID and defined manual locationname, with a theme-specific divider background. Removed the redundant Service address heading in grouped mode. Disabled Edit location and Disable location placeholders respect Change customer package; Disable is shown only for enabled, non-primary locations without any non-cancelled package (checked before display filtering). No write operations or changes to ungrouped addresses. Runtime acceptance pending.

## 0.2.12 (development)
- Package locations are service-only: include the default ship_locationnum and addresses explicitly assigned to visible packages; exclude current and historical billing-only addresses. Never fall back to a billing address for an unassigned package. With native location grouping enabled, the default service location is always the first header, including when it has no visible packages. An address with both billing and service roles is retained as a service location. Existing filtering, actions, permissions and ungrouped layout remain intact. Runtime acceptance pending.

## 0.2.13 (development)
- Add middle package timeline column with order/setup/last bill/next bill, conditional lifecycle controls, and package change history. Honor global and employee cust_pkg-display_times and native prepaid/suspended billing labels/conditions. Change package, Edit dates, Customize and Modify one-time charge controls follow legacy rights and state in the left column. History expands scoped predecessor summaries including older hidden packages. Mutation controls remain disabled; no write endpoints. Runtime acceptance pending.

## 0.2.14 (development)
- Label the middle column Important dates and move the permission-gated Edit dates control into its header. History opens a native modal with only date changed, changed by and changed-from package. Resolve the audit username from the matching h_cust_pkg insert/transition snapshot, not a later unrelated edit; unknown when audit data is missing. Preserve scoped predecessor chain and read-only mutation controls. Runtime acceptance pending.

## 0.2.15 (reports branch development candidate)
- Add a searchable Reports workspace using the existing light/dark theme, native employee session, and permission/configuration-filtered catalog derived from the Freeside 3.93 menu. The catalog distinguishes implemented native screens, related screens, pending ports, and read-only restrictions.
- Initial native, agent-scoped report forms/results for invoice lists and aging intervals, selected invoice/line-item filters, payments/credits/refunds (including unapplied/void/pending where applicable), customers/prospects/quotations/contacts, ZIP distribution, packages, service listings/availability, billing events/fees, outgoing message metadata, A/R aging and monthly/daily financial and signup totals. Add bounded CSV export, totals, sortable/paginated result tables, and period charts.
- Preserve read-only operation; do not expose arbitrary SQL, unmasked payment data, saved-search writes, bulk operations or report-triggered changes. Not all legacy reports or filters are implemented yet. No legacy Freeside installation changes or migrations.
- Unit tests and existing package tests passed locally; native database reconciliation, complete report parity, browser and live integration acceptance remain pending. Version is provisional, subject to concurrent branch integration.
- Add initial native payment/credit allocations, applied and package discount reports, inventory by agent and credit-limit incidents. Honor tax-class configuration and native rights; waived setup fees, tax exceptions and remaining advanced filters require further work.
