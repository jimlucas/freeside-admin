# Administrator manual

For system administrators and Freeside configuration managers.

## Current deployment
See root README for installation, Apache authentication, systemd and updates. Target Freeside 3.93. Use HTTPS and loopback backend. Inspect logs with `sudo journalctl -u freeside-admin -f`.

## Employees and permissions
Create employees and assign access groups in the legacy interface. Apache mode requires corresponding Apache credentials. Rights are additive across groups. Disabled employees are rejected on subsequent requests. Customer data requires View customer; listing/search also requires native listing rights as applicable. Configure agents in the legacy interface. Agent isolation still requires acceptance testing.

## Planned chapters
Package definitions and pricing; service definitions; provisioning exports; billing events; taxes; payment gateways; configuration; maintenance and troubleshooting. These configuration operations remain in the legacy interface for now.

## Advanced search (0.2.4)
Requires View customer and List customers or List all customers. Unfiltered browsing requires List all customers. Agent options are limited to permitted agents with customers. Uses parameterized PostgreSQL predicates and native status and current recurring package predicates. No schema changes. Runtime acceptance pending.

## Customer workspace (0.2.6)
Workspace endpoints require View customer and recheck native agent scope on every request. Locations use bill_location, ship_location, cust_location and the native disabled field. Notes use cust_main->notes; contact data uses native records and associations. No writes or schema changes. Runtime acceptance pending.

### Rich note security
FREESIDE_3_BRANCH uses CKEditor for notes and HTML::Defang in legacy display. Admin uses inert template parsing and reconstructs only allowlisted HTML nodes and attributes; restricted CSS properties and absolute HTTP(S)/mailto links only. No raw parsed nodes are attached, no external images or executable content, no CSP relaxation. Browser security regression tests pending.

### Package capacity (0.2.8)
Uses Freeside 3.93's native part_pkg->pkg_svc (effective nonzero service allowances, including service-linked packages) and cust_pkg->cust_svc (current instances). Remaining is max(0, (customer package quantity or 1) * effective configured quantity - provisioned count), matching cust_pkg->part_svc. Instances removed from package configuration remain visible. Existing View customer and agent scope checks and read-only guard are unchanged. No provisioning endpoints or database changes. Runtime acceptance pending.

### Package display filtering (0.2.9)
The customer workspace packages endpoint filters before serializing service details, using an inclusive local-date cutoff six calendar months ago. The show_old=1 query option restores older cancellations; the direct /customers/:id API keeps its original unfiltered package list. One-time classification uses the customer package frequency override or native definition frequency. View customer/agent scope and read-only database enforcement are unchanged.

### Native display settings (0.2.10)
The Packages workspace reads the authenticated employee's option('show_pkgnum') and FS::Conf->exists('cust_pkg-group_by_location') on each request, as in the Freeside 3.93 legacy package view. Do not substitute invoice_sections (invoice formatting). Addresses come from the scoped customer's native cust_location records, matched by cust_pkg.locationnum; missing assignments use owned ship/bill locations where available. No configuration or employee records are written. For future display changes, inspect the legacy renderer, native configuration definitions and employee options before implementing or changing defaults; document the mapping and test both enabled and disabled values.

### Grouped location header (0.2.11)
Uses native cust_location->location_label(no_prefix=>1) for address formatting (including countrydefault) and cust_location->label_prefix for the cust_location-label_prefix global setting. Always include a defined manual locationname per the requested display behavior, without duplicating it when the native prefix already matches. Eligibility mirrors legacy view/cust_main/locations.html: enabled location, Change customer package right (required by legacy edit/disable endpoints), and for Disable, no non-cancelled package and not a primary billing or shipping location. Check the complete scoped package list before filtering; do not call disable_if_unused, which writes. These are disabled UI placeholders only; no mutation endpoints are added.

### Service-only location selection (0.2.12)
Select customer-owned cust_location records only if referenced by cust_main.ship_locationnum or a visible cust_pkg.locationnum. This positively identifies service locations without querying or incorrectly exposing historical billing-only addresses. Shared billing/service addresses remain valid when used for service. No billing fallback for unassigned packages; preserve unknown-location handling and protect both primary addresses from disabling. Grouping continues to honor cust_pkg-group_by_location; when enabled, ship_locationnum has a dedicated first header, even without visible packages.

### Package timeline and actions (0.2.13)
Native sources: view/cust_main/packages/status.html, package.html and section.html (FREESIDE_3_BRANCH). Use cust_pkg.order_date/setup/last_bill/bill/change_date, definition is_prepaid and suspend_bill/no_suspend_bill options. Global or employee cust_pkg-display_times controls time display. The five requested lifecycle controls follow native state, definition frequency, main_pkgnum and scheduled change flags, and individual Suspend customer package, Suspend customer package later, Delay suspension events, Cancel customer package immediately and Cancel customer package later rights. Management controls follow Change customer package, Edit customer package dates, Change package contract end date, Customize customer package and Modify one-time charge rights. A recurring unbilled package may have suspension actions in the legacy view. Prior packages are resolved via change_pkgnum within the complete scoped customer's package list, with cycle protection; no cross-customer reads or writes. History is a read-only disclosure; other actions are placeholders.

### History attribution (0.2.14)
The package change modal uses the successor's change_date and change_pkgnum. It reads the native h_cust_pkg.history_user for an exact matching insert or a replace_new whose immediately preceding replace_old changed the transition fields, ordered by history_date/historynum. Both the predecessor and successor are resolved within the authorized customer's complete package list, and audit lookup restricts custnum and pkgnum. Missing transition evidence is reported as Unknown; do not infer an actor from order taker or subsequent edits. The global/employee cust_pkg-display_times and existing Edit dates rights continue to apply. No database writes.

## Navigation preferences

The authenticated employee's native Freeside `menu_position` option selects `top` (default) or `left`. Invalid values fall back to top. Change the preference in legacy Freeside; this application remains read-only. The profile endpoint refreshes the menu on navigation. Global `menu-prepend_links` entries are supported for HTTP(S) and root-relative URLs only; script URLs are intentionally excluded. The shared recursive menu currently exposes implemented customer routes using native access rights and existing API restrictions. Other legacy menu branches are not yet ported. No database changes are required.


### Customer Overview consolidation (customer-overview branch, unreleased)
Native references: Freeside 3.93 `view/cust_main/contacts_new.html`, `elements/change_password.html`, `misc/process/change-password.html`, and `FS::contact`. The Overview response now includes the scoped customer's native `cust_contact` associations; each contact retains its native contact ID, first/last display name, `contact_email`, `contact_phone`, and normalized `selfservice_access` state. Existing View customer and customer-agent scope checks occur before this data is read. No global configuration option or employee display preference controls the legacy secondary-contact table.

The dedicated Contacts workspace route is removed; the browser maps an old Contacts hash route to Overview without requesting the removed endpoint. Password controls are display-only. The Freeside 3.93 contact password process does not perform an employee-right check or customer-agent scope validation, so this application must not call it. A future write-enabled implementation must add scoped server-side authorization and native password-policy validation before enabling Change password. No writes, schema changes, or read-only guard changes are included.
