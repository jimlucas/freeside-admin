#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test "$(pwd -P)" = /var/www/freeside-admin || { echo 'Adjust paths for custom installation first'; exit 1; }
test "$(id -u)" = 0
if [ -L /var/www/html/admin ]; then
  echo "Remove the old /var/www/html/admin symlink before installing"; exit 1
fi
apt-get install -y libmojolicious-perl
runuser -u freeside -- perl -Ilib -c script/freeside-admin
install -m 0644 systemd/freeside-admin.service /etc/systemd/system/freeside-admin.service
systemctl daemon-reload
systemctl enable --now freeside-admin
systemctl restart freeside-admin
a2enmod proxy proxy_http
echo 'Review apache/freeside-admin.conf and include it in the TLS vhost; run apache2ctl configtest before reload.'
