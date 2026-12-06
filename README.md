# Freeside Admin 0.2.1

Development-only read-only integration with installed Freeside Perl modules and PostgreSQL. No schema migrations. Existing Freeside remains unchanged.

## Install / upgrade

Checkout at /var/www/freeside-admin. Remove the old /var/www/html/admin symlink (verify it is a symlink first). Protect the entire checkout from Apache direct access. Run git pull --ff-only and sudo sh bin/install.sh. Replace the old Alias configuration with apache/freeside-admin.conf inside the HTTPS virtual host, then apache2ctl configtest and systemctl reload apache2. Open /admin/. The service runs as freeside on loopback port 3100. Do not expose that port or proxy over plain HTTP.

Authentication defaults to Apache htpasswd. Run sudo sh bin/setup-auth.sh apache /absolute/path/to/existing/htpasswd before installation. For native database authentication instead run sudo sh bin/setup-auth.sh internal. The script generates root-only local configuration and a shared proxy secret outside Git. Apache overwrites incoming identity headers and authenticates before forwarding; backend requires the secret and enabled employee record. Use HTTPS only. Reinstall the systemd unit after changing modes and restart both services. Browser Basic credentials are cached; no application logout or rate limiter yet. External authentication modules are untested. View customer and agent restrictions are checked server-side.

The adapter uses FS::UID configuration discovery and native balance/status methods. PostgreSQL session read-only mode is set after Freeside initialization; use a database role with SELECT-only grants for stronger enforcement where compatible. Dashboard sums positive balances using Freeside balance_sql; individual balances use balance(). Reconcile these against legacy reports. Customer search is paginated. Dedicated billing, service and operations pages are placeholders.

## Diagnostics

systemctl status freeside-admin
journalctl -u freeside-admin -n 100 --no-pager
sudo -u freeside perl -Ilib -c script/freeside-admin

Integration has not been runtime-tested on a Freeside host. Verify authentication, disabled employees, restricted agents, direct customer URLs, balance accuracy, and database read-only behavior before any production use.

### Application sessions (0.2.2)
The browser signs in explicitly and receives an eight-hour opaque token, held in sessionStorage and revoked on logout. Sessions are in memory and require the current single-process daemon; restart invalidates them. Apache Basic credentials may remain cached independently; private browser windows are recommended for switching users. API clients must POST /api/login with Basic credentials and send X-Freeside-Session on subsequent requests. Profile shows the effective native View customer right. No database session writes are introduced.

## Upstream compatibility baseline
The authoritative source is [jimlucas/Freeside, FREESIDE_3_BRANCH](https://github.com/jimlucas/Freeside/tree/FREESIDE_3_BRANCH), not master (5.0). Target Freeside 3.93; installed custom build may differ from branch tip. Contact ownership is direct via contact.custnum; use cust_main->cust_contact and contact methods. Invoice recipient is inferred from configured invoice email destinations; independent message recipient flags are unavailable in this model. Runtime regression testing pending.
