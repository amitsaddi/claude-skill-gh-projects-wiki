#!/bin/bash
# Refuse to start a bulk run if the GraphQL bucket is too low.
# Usage: preflight-rate-limit.sh <issue_count>
# Estimates 3 GraphQL calls per issue (item-add + item-edit + safety margin).
# Exits 0 if budget OK, 1 with reset time + sleep advice if not.
set -uo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: $0 <issue_count>"
  exit 2
fi

count="$1"
required=$((count * 3))

remaining=$(gh api rate_limit --jq '.resources.graphql.remaining' 2>/dev/null || echo 0)
reset=$(gh api rate_limit --jq '.resources.graphql.reset' 2>/dev/null || echo 0)
now=$(date +%s)
wait_s=$((reset - now))
[ $wait_s -lt 0 ] && wait_s=0

if [ "$remaining" -ge "$required" ]; then
  echo "OK: graphql remaining=${remaining}, required=${required} (for ${count} issues)"
  exit 0
fi

echo "FAIL: graphql remaining=${remaining}, required=${required} (for ${count} issues)"
echo "      bucket resets in ${wait_s}s (at $(date -r ${reset} 2>/dev/null || echo 'unknown'))"
echo ""
echo "Options:"
echo "  - wait for reset and retry: until [ \"\$(gh api rate_limit --jq '.resources.graphql.remaining')\" -gt ${required} ]; do sleep 60; done"
echo "  - split the work across runs: each run with at most $((remaining / 3)) issues"
exit 1
