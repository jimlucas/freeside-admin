# Employee user manual

For customer service, office managers and technical support.

## Sign in and preferences
Open the admin interface over HTTPS and sign in. Select your username and gear in the upper right to open Profile. Change the theme or log out there. Apache may retain its own credentials; use a private window to switch identities. Theme is currently browser-local, not an employee database preference.

## Customer search
Use the customer search field and Customers view. Select a customer to see status, balance, packages and service labels. Search results depend on your permissions. The initial native smart search follows Freeside configuration; advanced search and richer customer records are under development.

## Planned chapters
Contacts and addresses, package and service operations, invoices and payments, support workflows and reporting. Use the legacy interface for operations not yet available.

Quick search supports customer number, names (including fuzzy and nickname matches on the tested installation), company, telephone and email. Street-address lookup will be available in the planned Advanced Customer Search; use the legacy advanced search in the meantime. Native matching depends on Freeside configuration.

Quick-search results were accepted as comparable to legacy Freeside on the development installation. Pagination has not yet been tested.

## Advanced Customer Search (0.2.4)
Choose Advanced Customer Search beneath Customers. Fill one or more fields; all populated criteria must match. Address fields match the same current location. Select billing, service (shipping or current recurring package location), or both. Choose exact, partial or starts-with matching, sort and page size. Canceled accounts are excluded by default unless a status is explicitly selected. Click Search customers, then select a result. Smart/fuzzy matching remains available in quick search. Clear filters resets the form. Runtime acceptance pending.

### Advanced search layout (0.2.5)
Status and agent appear first. Matching method remains below address fields. Click Customer, Status or Balance in the results header to sort; click again to reverse direction. Results per page is beside Previous at the bottom. Changing sort or page size returns to page one.

## Customer workspace (0.2.6)
Select a customer from search results. Overview shows account identity, contact and primary addresses. Contacts shows account phone/email and associated contacts with notification and self-service flags. Locations shows billing and default service side by side, additional enabled locations below, and a Show deactivated service addresses toggle. Enabled locations need not have a package. Notes shows comments and existing notes, including author, date and pinned state. Packages and Services retain basic summaries; Billing and History are planned. All tabs are read-only.

### Workspace refinement
Packages is the single customer tab for packages and their associated services. Packages with no services are explicitly identified. Notes preserve supported CKEditor formatting; unsafe content and external images are removed. Account comments remain plain text, matching legacy Freeside.

### Package service capacity (0.2.8)
Each package lists its configured service definitions, including those with no provisioned instances. Provisioned, Allowed and Remaining show the current instance count, total configured allowance and unused capacity. The allowance includes customer package quantity and linked service add-ons. Existing instances appear below their service definition with their native label and service number. Services no longer configured remain visible with zero allowance; over-allowance instances are retained. Cancelled packages show no provisionable remaining capacity. Use the legacy interface for provisioning; this view is read-only.

### Package display (0.2.9)
Packages default to non-cancelled records and cancellations within the past six calendar months. Show older cancelled packages restores all previously hidden records. Active recurring packages appear first, then other non-cancelled recurring packages, then cancelled recurring packages, then one-time charges. Package details are on the left and Services on the right (stacked on narrow screens). Each service shows (provisioned/allowed); provisioned service labels and IDs are directly beneath it. Add appears only for remaining capacity on non-cancelled packages; Add, Edit and Delete are disabled in read-only mode.

### Package display preferences (0.2.10)
The existing legacy employee preference show_pkgnum controls whether the package number precedes its name. The setting is off by default; change it in the legacy employee preferences until profile writes are supported. Package status appears on the right of the heading. When the global cust_pkg-group_by_location option is enabled, only locations with visible packages receive a single address header; the default service location is first and each group retains package ordering. When disabled, each package shows its service address. An unassigned package uses the default service or billing address when present and is labeled accordingly; unavailable locations are not substituted. Existing filters and read-only service actions remain in place.

### Grouped location headers (0.2.11)
Location headers show a single-line address, including the defined manual site ID/locationname and any distinct native configured site ID. Edit location appears for enabled locations when Change customer package is granted. Disable location additionally requires no non-cancelled package at that address and that it is neither the billing nor the default service location. Both actions are disabled while read-only; use the legacy interface to make changes. On narrow displays long address labels can scroll horizontally. Ungrouped addresses are unchanged.

### Service-only package locations (0.2.12)
The Packages workspace now includes only the default service location and locations used by the visible packages. Billing-only addresses (current or former) are not shown. Addresses also used for service remain visible in their service role. When grouping is enabled, the default service address is first even with no visible packages. A package without an assigned location uses the default service address if available; otherwise an unassigned address indicator is shown. Billing addresses are never substituted. Location and package ordering preferences are otherwise unchanged.

### Package timeline (0.2.13)
The middle package column shows Order, Setup, Last bill and Next bill (Renewed and Prepaid until for prepaid packages). Unrecorded or inapplicable dates show a dash; either the global or employee cust_pkg-display_times setting adds time. Lifecycle buttons appear according to legacy package status, package type, scheduled change, supplemental status and employee permissions. Change package, Edit dates, Customize and Modify one-time charge appear in package details where permitted. All mutation controls are disabled in read-only mode. When a package changed, the middle column shows the change date and predecessor; History can expand prior packages belonging to this customer, including older cancelled predecessors. Narrow screens stack the columns.

### Important dates and history modal (0.2.14)
Edit dates appears on the right of the Important dates heading when permitted. History opens a floating, read-only modal with Date changed, Changed by, and Changed from; each row describes a predecessor transition, most recent first. Changed by is the recorded history username (Unknown if the transition audit record is unavailable). Close the modal with Close or Escape. Modification controls remain disabled.

## Reports workspace (0.2.15 candidate)

Select **Reports** in the main sidebar. Categories follow the legacy Freeside report menu. Search the catalog or filter by availability. Native screens have an initial report form; related screens open existing Admin functionality; not-yet-ported reports explain their status. Your native employee rights and global Freeside configuration determine which entries appear.

Choose filters, then **Run report**. Click column headers to sort, select a page size and use Previous/Next. Totals (where supported) cover all matching rows rather than just the current page. Customer numbers link to the customer workspace only when your employee account has View customer. Period reports offer a chart and their exact values in a table. **Export CSV** downloads up to 10,000 matching rows with the current filters and sorting; if more match, narrow your filters and rerun. Date filters include both selected days in the server's local reporting timezone. For period reports monthly ranges cover whole calendar months.

This is a read-only development branch. Reports do not execute SQL submitted by employees; they do not process payments, resend invoices, modify data or manage saved searches. Some legacy reports and filters are still unported. See the administrator matrix before treating any native result as a replacement for legacy reports.
