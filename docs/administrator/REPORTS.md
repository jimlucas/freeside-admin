# Reports: implementation and acceptance matrix

## Baseline and scope

Repository: `jimlucas/freeside-admin`, branch `reports`. Based on master commit `1f0c9151b5312c1a996b17200626c3060e860aa4` (0.2.14). Source: `jimlucas/Freeside`, `FREESIDE_3_BRANCH` commit `bcc54ae`. The authoritative navigation inventory is `httemplate/elements/menu.html`, from the saved searches declarations through `%report_menu`; dynamic service categories use `FS::part_svc->svc_tables`, the type's `table_info` and `svc_table_fields`, and exports are discovered via `FS::part_export::export_info` and `test_export_report` availability.

This is an initial native implementation, not a legacy iframe or a proxy to Mason, and **not full parity**. The exact inventory and ACL/configuration predicates live in `lib/Freeside/Admin/ReportsCatalog.pm`. Forms, validation and SQL execution live in `Reports.pm`; no request supplies SQL identifiers or arbitrary code. `public/reports.js` renders the forms, catalog, tables and graphs in the existing light/dark Admin theme.

| Legacy category | Initial native screens | Remaining functionality |
|---|---|---|
| Saved searches | Employee's enabled saved-search labels are discovered | Replaying saved native searches, management/subscriptions (write operations blocked) |
| Prospects, quotations | Lists, basic advanced filters, prospect contacts | Full quotation pricing and advanced legacy report filters, full contact field parity |
| Customers | Number/name/company lists, referrals, USPS list, ZIP distribution, customer contacts, native signup aggregates | Active trouble tickets, customer timespan, exact advanced customer reports (related Admin search only), signup-date and churn graphs, all legacy customer fields, drilldowns and breakdowns |
| Invoices | All, open (0/15/30/60/90/120 days), advanced, voided, line items | Full advanced filter/display coverage (gross discounts, most recent per customer, multiple selections), invoice/receipt drilldowns, tax/usage details |
| Discounts | Applied discount detail and package discounts | Discount graph, waived setup fees and full legacy filter coverage |
| Payments | Payment list, voided, unapplied, pending, application detail | Batches, aging, history, masks/filter variants, group subtotals, receipt links |
| Packages | All, suspended, unconfigured services, contract dates, advanced filters | Definitions, summary, suspension summary, cost/churn graphs, FCC 477, remaining advanced package/location/report-option filters |
| Services | Linked service lists for audited native sort fields; unprovisioned service report | Definitions, advanced service filters, never-login/unlinked, specialized phone/DSL and export tests; full per-service fields |
| Inventory | Agent-assigned inventory counts by class | Inventory activity, unassigned/global inventory and drilldowns |
| Usage, Tickets, Employees | Permission-filtered catalog | All individual report engines, including RT-native ticket permissions |
| Billing events | Event and fee summaries | Event status detail/filter parity, output links; rerun/delete/resend excluded |
| Financial | Monthly/daily sales/credits/receipts from native period engine, A/R aging, credit and refund lists, void/unapplied variants, credit application detail | Tax, E911, prepaid income, rated-call sales, commission/advertising reports, customer accounting summary, full application filters, all legacy display/filter variants |
| Logs | Scoped customer-linked outgoing message metadata and credit-limit incidents | System logs and message details |
| SQL Query | Catalog entry only when Raw SQL right granted; explicitly blocked | General SQL execution not permitted by current development scope |

Fixed report columns include customer number/name, record keys, domain fields and native monetary/status/date expressions. The user may drill down to the existing customer workspace only with its existing View customer right. This branch does not yet implement the legacy `cust-fields` selectable/custom column configuration, exact report-specific employee preferences, arbitrary advanced multi-selects, legacy drill-through, additional export formats, or saved report parameters. It does not add replacement configuration/preferences. Fixed date display follows the current Admin date formatting; filtering uses server-local inclusive calendar dates, as opposed to all legacy per-report date presentation details. Monthly graph dates select the containing months, with 24-month maximum (rolling 12-month option); daily ranges are bounded to 31 days (DST tolerance). CSV export is bounded to 10,000 matching rows and refused if the result exceeds that limit. CSV formula-like strings are escaped; spreadsheet applications may nevertheless interpret IDs or ZIPs as numeric when opening CSV, so import those columns as text.

## Authorization

The catalog is generated per request from the authenticated native employee and FS::Conf; `/api/reports/:id` and `/api/reports/:id/run` rebuild the allowlist before running a report. Routes use the same application token/trusted employee guard and read-only database initialization as existing APIs. Reports are not blanket-gated by View customer: the legacy category/result ACLs are independent. Linked customer data uses `agentnums_sql(table=>'cust_main')`, prospects use prospect scope, contacts use their source's scope, quotations require the scoped owning customer or prospect, and ZIP aggregation adds the missing legacy agent scope. A requested agent is an additional bound filter, never an override. Legacy refund/pending payment result pages require Basic payment and refund reports in addition to the menu gate; signup date requires Financial reports and outgoing message results require View email logs. These stricter result rights are enforced rather than relying on menu visibility.

No unlinked service rows, unlinked/system outgoing messages, payment instrument numbers, account details, credentials, message bodies, saved-search parameters, arbitrary SQL, data configuration, or report actions with writes are exposed. No report endpoints are POST/PUT/DELETE. Keep the PostgreSQL transaction guard enabled and use a SELECT-only database role if compatible. Permission changes take effect at the next request. Do not grant broad permissions solely to make the menu appear complete.

## Native config and preferences

| Setting | Behavior |
|---|---|
| `ticket_system` | Ticket category and active trouble ticket entry visible when enabled (pending) |
| `usps_webtools-userid`, `usps_webtools-password` | Both configured to expose USPS list; values never serialized |
| `part_pkg-show_fcc_options` | FCC 477 menu entry (pending) |
| `batch-enable`, `batch-enable_payby` | Payment batches entry (pending) |
| `payment-history-report` | Payment history entry (pending) |
| `enable_taxclasses` | Payment/credit allocation reports show tax class and expose a filter only when enabled |
| `enable_taxproducts` | Internal/vendor tax labeling and vendor report entry (pending) |
| `cust_bill-enable_promised_date` | Advanced invoice promised date filter shown when configured; all dates when unset |
| `hidecancelledcustomers` | Customer browse defaults exclude cancelled when set; employee can select include |
| `cust_main-default_agent_custid` | Customer list includes agent customer ID and uses numeric agent IDs for default number ordering where possible |
| `money_char` | Report currency symbol; fallback $ |
| `date_format` | Native daily period engine uses configured format; other report cell display still uses existing Admin browser date display |
| `cust-fields`, employee report/display preferences | Legacy customizable customer columns/preferences need a future port; not silently replaced by new config |

Saved search ownership is read via the native employee saved_search method; no writes or arbitrary URL execution. Service access rights use the native service plural names and advanced/unlinked rights. See the catalog predicates for the exact rights by leaf.

## Source references and reconciliation

Native paths to compare: `search/cust_bill.html`, `search/report_cust_bill.html`, `search/cust_bill_void.html`, `search/cust_bill_pkg.html`, `search/elements/cust_pay_or_refund.html`, `search/cust_credit.html`, `search/cust_credit_void.html`, `search/cust_pkg.cgi`, `search/cust_pkg-date.html`, `search/unprovisioned_services.html`, `search/cust_main.cgi`, `search/cust_main-zip.html`, `search/contact.html`, `search/prospect_main.html`, `search/quotation.html`, `search/cust_event.html`, `search/cust_event_fee.html`, `search/cust_msg.html`, `search/report_receivables.cgi` and `search/elements/cust_main_dayranges.html`, `graph/money_time.cgi`, `graph/money_time_daily.cgi`, `graph/report_cust_signup.html`. Review model methods: `FS::cust_bill::{owed_sql,paid_sql,credited_sql}`, `FS::cust_pay/cust_credit/cust_refund::unapplied_sql`, `FS::cust_main::{cust_status_sql,balance_sql,balance_date_sql}`, `FS::cust_pkg` native status SQL methods, and `FS::cust_event/cust_event_fee::join_sql`. Period calculations use `FS::Report::Table::{Monthly,Daily}` and audited observables from `FS::Report::Table`. Legacy unprovisioned service report uses definition quantities, not the package workspace's extended quantity/add-on capacity display.

Additional reference pages: `search/cust_bill_pay_pkg.html`, `search/cust_credit_bill_pkg.html`, `search/cust_bill_pkg_discount.html`, `search/cust_pkg_discount.html`, `search/agent_inventory.html`, and `search/cust_main_credit_limit.html`. Package discount status follows `FS::cust_pkg_discount::status`; inventory availability follows `FS::inventory_class::{num_avail,num_used,num_total}`. Allocation reports total the allocated amount only, preventing duplicated totals when a payment or credit funds multiple invoice lines. Verify the special tax and waived-setup cases before relying on the report totals. Credit-limit incidents additionally enforce agent scope, which the legacy report omitted.

Before deploying:

1. Verify installed module/schema compatibility (especially local customizations), compile daemon with actual Freeside/Mojolicious, confirm no extra dependencies or migrations. Run `prove -lv t/reports.t t/package-capacity.t`.
2. Test restricted employee and all-agent employee in separate sessions. Verify catalog visibility, direct detail and run URLs, denied rights, agent filtering, report totals, CSV and expired tokens. Test a customer/agent outside the employee scope.
3. Test enabled/disabled config values above and missing defaults. Verify service table names and dynamic menu items, including the local service/export plugins.
4. Compare each native screen against the same legacy report with identical filters, dates and account scope on a representative development database. Specifically reconcile open invoice age cutoffs, A/R cutoff/DST buckets, unapplied funds and period totals. Verify all native financial formulas against legacy results before relying on them.
5. Test multiple page sizes, stable sort, empty results, CSV correctness and the export cap. Test light/dark themes, small displays, no browser exceptions, and navigation back to other modules.
6. Measure query plans and runtime on realistic data volumes. The initial invoice queries use native owed/paid/credited expressions; legacy invoice search uses aggregate joins for performance, so large-dataset query performance must be measured and optimized before production. The native report queries are synchronous and may be expensive. No database changes are authorized.
7. Complete outstanding report engines and filter/column/permission parity, then repeat live acceptance for each category.

Automated validation in the development workspace used minimal Freeside test doubles; no installed Freeside backend, database, Mojolicious runtime or usable Chromium executable was available. The test suite passed 78 report assertions plus 89 existing package assertions. Syntax checked both report modules (catalog and test-double runtime) and JS files. Browser launch and native daemon compilation cannot be treated as successful. No live data was accessed.

### Report navigation

The employee profile exposes the authorized report catalog as a recursive Reports menu. Category paths become nested groups; empty groups are omitted. The shared navigation renderer handles top and left menu positions. Native and unavailable report entries retain their direct routes and status; related entries open their existing Admin screen. The old #reports route provides navigation guidance only. Report detail and execution endpoints continue to enforce authorization independently.
