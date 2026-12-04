# Freeside Admin

Version 0.1.0 — standalone UI prototype. Demonstration data only; no production database access or mutations.

Clone into /var/www/html/freeside-admin. Before cloning, configure Apache to deny the entire checkout and expose only public/ via a dedicated virtual host or Alias. See apache/freeside-admin.conf. For local preview: cd public && python3 -m http.server 8080 --bind 127.0.0.1

The interface is intentionally dependency-free for this first iteration. Future releases will add a Perl/Mojolicious adapter to installed FS::* modules, authenticated employee context, agent restrictions, and read-only customer queries before enabling writes.

Do not use this prototype for real customer information.
