# Administrator manual

For system administrators and Freeside configuration managers.

## Current deployment
See root README for installation, Apache authentication, systemd and updates. Target Freeside 3.93. Use HTTPS and loopback backend. Inspect logs with `sudo journalctl -u freeside-admin -f`.

## Employees and permissions
Create employees and assign access groups in the legacy interface. Apache mode requires corresponding Apache credentials. Rights are additive across groups. Disabled employees are rejected on subsequent requests. Customer data requires View customer; listing/search also requires native listing rights as applicable. Configure agents in the legacy interface. Agent isolation still requires acceptance testing.

## Planned chapters
Package definitions and pricing; service definitions; provisioning exports; billing events; taxes; payment gateways; configuration; maintenance and troubleshooting. These configuration operations remain in the legacy interface for now.
