#!/usr/bin/env bash
# Waits (15 minutes at most) until public DNS gives SITE_IP for SITE_DOMAIN:
# the certificate cannot be issued before that.
set -euo pipefail
: "${SITE_DOMAIN:?}" "${SITE_IP:?}"
for i in $(seq 1 90); do
  got="$(dig +short A "$SITE_DOMAIN" @1.1.1.1 | tail -n1 || true)"
  if [ "$got" = "$SITE_IP" ]; then echo "$SITE_DOMAIN -> $got"; exit 0; fi
  echo "waiting: $SITE_DOMAIN answers '${got:-nothing}', want $SITE_IP"
  sleep 10
done
echo "::error title=DNS record missing::$SITE_DOMAIN does not point at $SITE_IP. Add an A record with that value, then run this workflow again."
exit 1
