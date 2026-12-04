#!/bin/sh
set -eu
test "$(id -u)" = 0
umask 077
mkdir -p /etc/freeside-admin
mode="${1:-apache}"
case "$mode" in
apache)
  test "$#" = 2 || { echo "Usage: sh bin/setup-auth.sh apache /absolute/path/to/htpasswd"; exit 1; }
  case "$2" in /*) ;; *) exit 1;; esac
  test -f "$2"
  case "$2" in *[!a-zA-Z0-9_./-]*) echo 'Unsupported password file path'; exit 1;; esac
  secret=$(openssl rand -hex 32)
  printf 'FREESIDE_ADMIN_AUTH=apache\nFREESIDE_ADMIN_PROXY_SECRET=%s\n' "$secret" > /etc/freeside-admin/auth.env
  cat > /etc/freeside-admin/apache-auth.conf <<EOF
<Location "/admin/">
    AuthType Basic
    AuthName "Freeside"
    AuthBasicProvider file
    AuthUserFile "$2"
    Require valid-user
    RequestHeader unset X-Freeside-Employee
    RequestHeader unset X-Freeside-Proxy-Secret
    RequestHeader set X-Freeside-Employee "expr=%{REMOTE_USER}"
    RequestHeader set X-Freeside-Proxy-Secret "$secret"
    RequestHeader unset Authorization
</Location>
EOF
  a2enmod headers auth_basic authn_file proxy proxy_http
  ;;
internal)
  printf 'FREESIDE_ADMIN_AUTH=internal\n' > /etc/freeside-admin/auth.env
  printf '<Location "/admin/">\n    Require all granted\n    RequestHeader unset X-Freeside-Employee\n    RequestHeader unset X-Freeside-Proxy-Secret\n</Location>\n' > /etc/freeside-admin/apache-auth.conf
  a2enmod headers proxy proxy_http
  ;;
*) exit 1;;
esac
chmod 600 /etc/freeside-admin/auth.env /etc/freeside-admin/apache-auth.conf
echo 'Authentication configured. Reinstall service definition, restart backend, validate Apache and reload.'
