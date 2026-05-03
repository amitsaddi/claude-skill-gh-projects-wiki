#!/bin/bash
# Verify gh is authenticated with the scopes needed for Projects v2 + wiki bulk ops.
# Required scopes: repo, project, read:org, workflow.
# Default `gh auth login` does NOT include `project` — must be added explicitly.
# Exits 0 if all scopes present, 1 with remediation hint if any missing.
set -uo pipefail

REQUIRED_SCOPES="repo project read:org workflow"

if ! command -v gh >/dev/null 2>&1; then
  echo "FAIL: gh CLI not found. Install from https://cli.github.com/"
  exit 1
fi

status=$(gh auth status 2>&1)
if ! echo "$status" | grep -q "Logged in"; then
  echo "FAIL: gh is not authenticated. Run: gh auth login --hostname github.com --git-protocol https --web --scopes \"repo,project,read:org,workflow\""
  exit 1
fi

# Extract the Token scopes line
scopes_line=$(echo "$status" | grep -i "Token scopes:" | head -1)
if [ -z "$scopes_line" ]; then
  echo "FAIL: could not read token scopes from gh auth status"
  exit 1
fi

missing=""
for scope in $REQUIRED_SCOPES; do
  # gh prints scopes wrapped in single quotes, comma-separated
  if ! echo "$scopes_line" | grep -qE "['\"]${scope}['\"]"; then
    missing="${missing} ${scope}"
  fi
done

if [ -n "$missing" ]; then
  echo "FAIL: missing required gh scopes:${missing}"
  echo "Fix with: gh auth refresh -s $(echo $missing | tr ' ' ',')"
  exit 1
fi

echo "OK: gh authenticated with all required scopes (${REQUIRED_SCOPES})"
exit 0
