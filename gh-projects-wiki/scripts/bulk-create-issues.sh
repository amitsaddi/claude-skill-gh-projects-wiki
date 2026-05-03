#!/bin/bash
# THE script. Bulk-create issues, add to a Projects v2 board, set a custom field, optionally close.
# Uses the lean per-issue pattern (2 GraphQL calls per issue, flat cost regardless of board size).
#
# Usage:
#   bulk-create-issues.sh \
#     --repo <owner/repo> \
#     --project-number <N> \
#     --project-owner <handle> \
#     --field-name <FieldName> \
#     --issues-file <path/to/issues.json>
#
# issues.json format (see references/input-format.md):
#   [
#     {"title": "...", "body": "...", "field_value": "phase-0", "state": "open"},
#     {"title": "...", "body": "...", "field_value": "phase-1", "state": "closed"},
#     ...
#   ]
#
# Throttle: 3s between issues (5s on retry). NOT overridable — exceeding 80/min hits the
# secondary content-creation abuse limit.
#
# Bash 3.2 compatible (default macOS bash). No `declare -A`.

set -uo pipefail

REPO=""
NUM=""
OWNER=""
FIELD=""
FILE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="$2"; shift 2;;
    --project-number) NUM="$2"; shift 2;;
    --project-owner) OWNER="$2"; shift 2;;
    --field-name) FIELD="$2"; shift 2;;
    --issues-file) FILE="$2"; shift 2;;
    *) echo "Unknown flag: $1" >&2; exit 2;;
  esac
done

flag_for_var() {
  case "$1" in
    REPO) echo "--repo" ;;
    NUM) echo "--project-number" ;;
    OWNER) echo "--project-owner" ;;
    FIELD) echo "--field-name" ;;
    FILE) echo "--issues-file" ;;
  esac
}
for var in REPO NUM OWNER FIELD FILE; do
  if [ -z "$(eval echo \$$var)" ]; then
    echo "FAIL: missing required flag $(flag_for_var $var)" >&2
    exit 2
  fi
done

if [ ! -f "$FILE" ]; then
  echo "FAIL: issues file not found: $FILE" >&2
  exit 2
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "FAIL: jq not installed (required to parse issues.json)" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# --- Pre-flight: auth + scopes ---
if ! "${SCRIPT_DIR}/check-gh-auth.sh" >/dev/null; then
  "${SCRIPT_DIR}/check-gh-auth.sh"
  exit 1
fi

# --- Pre-flight: rate limit ---
issue_count=$(jq 'length' "$FILE")
echo "Pre-flight: ${issue_count} issues to create on ${REPO} → project #${NUM} (${OWNER}), field=${FIELD}"
if ! "${SCRIPT_DIR}/preflight-rate-limit.sh" "$issue_count"; then
  exit 1
fi

# --- Capture project + field IDs once ---
ID_OUT=$("${SCRIPT_DIR}/capture-project-ids.sh" "$NUM" "$OWNER" "$FIELD" 2>&1)
if echo "$ID_OUT" | grep -q "^FAIL"; then
  echo "$ID_OUT" >&2
  exit 1
fi
eval "$ID_OUT"
echo "Captured: PROJECT_ID=${PROJECT_ID}, FIELD_ID=${FIELD_ID}"

# Translate field_value (option name) → option ID
opt_id_for() {
  local name="$1"
  local var="OPT_$(echo "$name" | tr '-' '_' | tr -c 'A-Za-z0-9_\n' '_')"
  eval echo "\${${var}:-}"
}

# --- Per-issue lean pattern ---
total=$issue_count
i=0
ok=0
fail=0

# Iterate without losing newlines in titles/bodies — read each entry as a single JSON object
jq -c '.[]' "$FILE" | while IFS= read -r entry; do
  i=$((i + 1))
  title=$(echo "$entry" | jq -r '.title')
  body=$(echo "$entry" | jq -r '.body')
  field_value=$(echo "$entry" | jq -r '.field_value // empty')
  state=$(echo "$entry" | jq -r '.state // "open"')

  # Lookup option ID (allow no field_value for issues that just go on the board untagged)
  opt=""
  if [ -n "$field_value" ]; then
    opt=$(opt_id_for "$field_value")
    if [ -z "$opt" ]; then
      echo "[${i}/${total}] FAIL: unknown option '${field_value}' for field '${FIELD}' — skipping"
      fail=$((fail + 1))
      sleep 3
      continue
    fi
  fi

  # 1. Create issue (REST under the hood, but the gh CLI uses GraphQL for many ops)
  url=$(gh issue create -R "$REPO" --title "$title" --body "$body" 2>&1)
  num=$(echo "$url" | grep -oE '[0-9]+$')
  if [ -z "$num" ]; then
    echo "[${i}/${total}] FAIL create: $title -> $url"
    fail=$((fail + 1))
    sleep 5
    continue
  fi

  # 2. Add to project + capture item id INLINE (the lean pattern — no item-list polling)
  item_id=$(gh project item-add "$NUM" --owner "$OWNER" --url "$url" --format json --jq '.id' 2>&1)
  if [ -z "$item_id" ] || echo "$item_id" | grep -qiE "error|fail"; then
    echo "[${i}/${total}] FAIL item-add for #${num}: $item_id"
    fail=$((fail + 1))
    sleep 5
    continue
  fi

  # 3. Set custom field (only if field_value provided)
  if [ -n "$opt" ]; then
    if ! gh project item-edit --id "$item_id" --project-id "$PROJECT_ID" \
      --field-id "$FIELD_ID" --single-select-option-id "$opt" >/dev/null 2>&1; then
      echo "[${i}/${total}] WARN field-set failed for #${num} (issue created, item added)"
    fi
  fi

  # 4. Close if requested
  if [ "$state" = "closed" ]; then
    gh issue close "$num" -R "$REPO" --reason completed >/dev/null 2>&1
  fi

  echo "[${i}/${total}] #${num} [${field_value:-no-tag}, ${state}] ${title}"
  ok=$((ok + 1))

  # Throttle — non-overridable. Required to stay under the secondary abuse limit.
  sleep 3
done

echo ""
echo "Done. Created: ${ok} (out of ${total} attempted)."
[ "$fail" -gt 0 ] && echo "Failed: ${fail}. Check output above; rerun with a filtered issues.json."
