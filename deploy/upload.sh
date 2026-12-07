#!/usr/bin/env bash
# Hands ./_site to the server. The key used here can do only that: the server
# decides what happens next, with its own program, for domains on its own list.
set -euo pipefail
: "${SITE_DOMAIN:?}" "${DEPLOY_HOST:?The secret DEPLOY_HOST is not set}" "${DEPLOY_USER:?The secret DEPLOY_USER is not set}"
: "${DEPLOY_SSH_KEY:?The secret DEPLOY_SSH_KEY is not set}" "${DEPLOY_KNOWN_HOSTS:?The secret DEPLOY_KNOWN_HOSTS is not set}"
[[ "$SITE_DOMAIN" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]] || { echo "SITE_DOMAIN is not a domain name."; exit 1; }
umask 077
mkdir -p ~/.ssh
printf '%s\n' "$DEPLOY_SSH_KEY" > ~/.ssh/deploy_key
printf '%s\n' "$DEPLOY_KNOWN_HOSTS" > ~/.ssh/known_hosts
trap 'rm -f ~/.ssh/deploy_key' EXIT
tar -C _site -czf - . | ssh -i ~/.ssh/deploy_key -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=20 \
    "$DEPLOY_USER@$DEPLOY_HOST" "publish $SITE_DOMAIN" \
  || { echo "::error title=Publish failed::The server refused or could not be reached (is port 22 open to GitHub?). See the lines above."; exit 1; }
