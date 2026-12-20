#!/bin/sh
# Certbot deploy hook: reload Apache after a certificate renewal.
set -e
apachectl configtest
systemctl reload apache2
