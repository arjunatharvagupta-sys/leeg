#!/usr/bin/env bash
#
# One-command production deploy for the Leeg web app.
#
# Rebuilds web/ (typecheck + vite build) and ships web/dist to
# simplyleeg.netlify.app in one command — no more dragging dist/ into the
# dashboard.
#
# The build command and publish directory come from netlify.toml at the repo
# root ([build] base = "web", command = "npm run build", publish = "dist"),
# so the CLI output is byte-for-byte what the dashboard's manual deploys
# upload.
#
# One-time setup (run once from the repo root):
#   npx --yes netlify-cli login
#
# CI / token setup (alternative to login):
#   export NETLIFY_AUTH_TOKEN=<your personal access token>
#
# Usage:
#   ./deploy.sh                     # build + production deploy to simplyleeg
#   ./deploy.sh --message "Fix X"   # extra flags are passed through to netlify
#
set -euo pipefail
cd "$(dirname "$0")"

# The site to ship to (use the site ID, not the name — the CLI sometimes
# fails to resolve the name even for sites you own). Override with
# NETLIFY_SITE_ID if the site ever changes.
SITE_ID="${NETLIFY_SITE_ID:-6c8633f7-f146-4e09-87cb-2744023f9667}"

# Pass the publish dir as an absolute path: some CLI versions resolve
# netlify.toml's `publish` against the config dir instead of `base` (so
# "dist" would become <root>/dist instead of <root>/web/dist). An absolute
# --dir cannot be misresolved.
PUBLISH_DIR="$(pwd)/web/dist"

echo "→ Building web/ and deploying '${SITE_ID}' to Netlify (production)…"
npx --yes netlify-cli deploy --prod --site "$SITE_ID" --dir "$PUBLISH_DIR" "$@"
