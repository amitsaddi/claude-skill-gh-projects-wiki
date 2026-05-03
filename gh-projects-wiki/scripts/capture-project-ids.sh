#!/bin/bash
# One-shot: capture the project ID + a custom field's ID + all its option IDs.
# Cache the output and reuse for the whole session — never re-query per issue.
#
# Usage: capture-project-ids.sh <project_number> <project_owner> <field_name>
# Example: capture-project-ids.sh 8 amitsaddi Phase
#
# Output (to stdout, one var per line — eval-able):
#   PROJECT_ID="PVT_..."
#   FIELD_ID="PVTSSF_..."
#   OPT_phase_0="7d9ecbf0"
#   OPT_phase_1="e29075f7"
#   ...
#
# Hyphens in option names become underscores in the OPT_ var name.

set -uo pipefail

if [ $# -lt 3 ]; then
  echo "Usage: $0 <project_number> <project_owner> <field_name>" >&2
  exit 2
fi

NUM="$1"
OWNER="$2"
FIELD="$3"

# Detect owner type (user vs org) — required for the GraphQL query
OWNER_TYPE=$(gh api "users/${OWNER}" --jq '.type' 2>/dev/null || echo "")
if [ -z "$OWNER_TYPE" ]; then
  echo "FAIL: could not resolve owner ${OWNER} on github.com" >&2
  exit 1
fi

# Use gh project view to fetch the project ID (1 query)
PROJECT_ID=$(gh project view "$NUM" --owner "$OWNER" --format json --jq '.id' 2>/dev/null)
if [ -z "$PROJECT_ID" ]; then
  echo "FAIL: could not fetch project #${NUM} for owner ${OWNER}" >&2
  exit 1
fi

# Use gh project field-list to fetch field + options (1 query)
FIELD_JSON=$(gh project field-list "$NUM" --owner "$OWNER" --format json \
  --jq ".fields[] | select(.name == \"${FIELD}\")" 2>/dev/null)
if [ -z "$FIELD_JSON" ]; then
  echo "FAIL: field '${FIELD}' not found on project #${NUM}" >&2
  exit 1
fi

FIELD_ID=$(echo "$FIELD_JSON" | jq -r '.id')
FIELD_TYPE=$(echo "$FIELD_JSON" | jq -r '.type')

echo "PROJECT_ID=\"${PROJECT_ID}\""
echo "FIELD_ID=\"${FIELD_ID}\""
echo "FIELD_TYPE=\"${FIELD_TYPE}\""

# Emit option IDs only for single-select fields
if [ "$FIELD_TYPE" = "ProjectV2SingleSelectField" ]; then
  echo "$FIELD_JSON" | jq -r '.options[] | "OPT_\(.name | gsub("-"; "_") | gsub("[^A-Za-z0-9_]"; "_"))=\"\(.id)\""'
fi
