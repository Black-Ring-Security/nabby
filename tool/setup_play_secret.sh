#!/usr/bin/env bash
# Uploads a Google Play service-account JSON to the repo's Actions secrets so
# the Release workflow can push AABs to Play Console automatically.
#
# Usage (from project root):
#   bash tool/setup_play_secret.sh Black-Ring-Security/nabby ~/Downloads/play-api.json
#
# Create the JSON in Google Cloud (service account key), invite that account in
# Play Console → Users and permissions, then run this once. See PUBLISHING.md.
set -euo pipefail
REPO="${1:?usage: $0 owner/repo path/to/service-account.json}"
JSON="${2:?usage: $0 owner/repo path/to/service-account.json}"
[ -f "$JSON" ] || { echo "Missing JSON file: $JSON" >&2; exit 1; }
# Basic sanity: must look like a service-account key.
grep -q '"type"[[:space:]]*:[[:space:]]*"service_account"' "$JSON" \
  || { echo "File does not look like a GCP service-account JSON" >&2; exit 1; }
gh secret set PLAY_SERVICE_ACCOUNT_JSON --repo "$REPO" < "$JSON"
echo "PLAY_SERVICE_ACCOUNT_JSON saved to $REPO"
echo "Next tag v* will upload the AAB to Play (draft on production by default)."
