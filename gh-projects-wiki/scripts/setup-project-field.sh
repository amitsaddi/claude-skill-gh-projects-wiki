#!/bin/bash
# Create a custom single-select field on a Projects v2 board, with the given options.
# Safe ONLY for new fields. Never use this to mutate an existing field — see
# references/anti-patterns.md "updateProjectV2Field destroys option IDs".
#
# Usage: setup-project-field.sh <project_number> <project_owner> <field_name> <opt1,opt2,...>
# Example: setup-project-field.sh 8 amitsaddi Phase "phase-0,phase-1,phase-2,cross-cutting,post-launch"

set -uo pipefail

if [ $# -lt 4 ]; then
  echo "Usage: $0 <project_number> <project_owner> <field_name> <opt1,opt2,...>" >&2
  exit 2
fi

NUM="$1"
OWNER="$2"
FIELD="$3"
OPTS="$4"

# Refuse if a field with this name already exists — protects against the
# updateProjectV2Field anti-pattern.
existing=$(gh project field-list "$NUM" --owner "$OWNER" --format json \
  --jq ".fields[] | select(.name == \"${FIELD}\") | .id" 2>/dev/null)
if [ -n "$existing" ]; then
  echo "FAIL: field '${FIELD}' already exists on project #${NUM} (id: ${existing})" >&2
  echo "      To add new options to an existing field, use the GitHub web UI." >&2
  echo "      Mutating via GraphQL replaces all option IDs and blanks every item with a value." >&2
  exit 1
fi

gh project field-create "$NUM" --owner "$OWNER" \
  --name "$FIELD" --data-type SINGLE_SELECT \
  --single-select-options "$OPTS"

echo "OK: field '${FIELD}' created on project #${NUM} with options: ${OPTS}"
echo "Now run: scripts/capture-project-ids.sh ${NUM} ${OWNER} ${FIELD}"
