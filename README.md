# Freeside Admin 0.2.0

Development-only read-only integration with installed Freeside Perl modules and PostgreSQL. No schema migrations. Existing Freeside remains unchanged.

## Install / upgrade

Checkout at /var/www/freeside-admin. Remove the old /var/www/html/admin symlink (verify it is a symlink first). Protect the entire checkout from Apache direct access. Run git pull --ff-only and sudo sh bin/install.sh. Replace the old Alias configuration with apache/freeside-admin.conf inside the HTTPS virtual host, then apache2ctl configtest and systemctl reload apache2. Open /admin/. The service runs as freeside on loopback port 3100. Do not expose that port or proxy over plain HTTP.

Authentication uses HTTP Basic with existing Freeside credentials, checked on every API request using FS::Auth. Browser caches credentials; close the browser session to sign out (browser dependent). No SSO, MFA or application rate limiter yet. Restrict the development vhost to trusted users/networks. External authentication modules are untested. View customer and agent restrictions are checked server-side. No customer data is embedded in static assets.

The adapter uses FS::UID configuration discovery and native balance/status methods. PostgreSQL session read-only mode is set after Freeside initialization; use a database role with SELECT-only grants for stronger enforcement where compatible. Dashboard sums positive balances using Freeside balance_sql; individual balances use balance(). Reconcile these against legacy reports. Customer search is paginated. Dedicated billing, service and operations pages are placeholders.

## Diagnostics

systemctl status freeside-admin
journalctl -u freeside-admin -n 100 --no-pager
sudo -u freeside perl -Ilib -c script/freeside-admin

Integration has not been runtime-tested on a Freeside host. Verify authentication, disabled employees, restricted agents, direct customer URLs, balance accuracy, and database read-only behavior before any production use.
