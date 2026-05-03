# Anti-patterns — what NEVER to do

Read this **before** writing any bulk script. These are not style preferences — they have specific, painful failure modes that cost hours.

## 1. NEVER `gh project item-list` per iteration to find a new item's ID

**Wrong:**
```bash
for issue in ...; do
  gh issue create ...
  # then to find the project item id:
  item_id=$(gh project item-list <N> --owner <X> --format json --limit 200 \
    --jq ".items[] | select(.content.number == ${num}) | .id")
  gh project item-edit --id "$item_id" --field-id ... --single-select-option-id ...
done
```

**Why it's wrong.** `gh project item-list` runs a GraphQL query that fetches *every item* on the board with *every field value* attached. GraphQL costs scale with query complexity (nodes returned). As the board grows from 0 → 80 items, each `item-list` call gets more expensive. Polling once per issue (sometimes 3× on retry) burns through the 5,000-pt/hr GraphQL budget at around 80 issues. Hard stop, 1-hour wait.

**Right:**
```bash
for issue in ...; do
  url=$(gh issue create ... )
  item_id=$(gh project item-add <N> --owner <X> --url "$url" --format json --jq '.id')
  gh project item-edit --id "$item_id" --field-id ... --single-select-option-id ...
  sleep 3
done
```

`gh project item-add` returns the new item ID directly in the mutation response. Two GraphQL calls per issue, flat cost regardless of board size. Works even when auto-add is enabled (the explicit add is idempotent for the same project + content pairing).

## 2. NEVER `updateProjectV2Field` GraphQL mutation to add or rename single-select options

**Wrong:**
```graphql
mutation {
  updateProjectV2Field(input: {
    fieldId: "PVTSSF_..."
    name: "Phase"
    singleSelectOptions: [
      {name: "phase-0"}, {name: "phase-1"}, ..., {name: "phase-12"}  # adding new option
    ]
  }) { ... }
}
```

**Why it's wrong.** This mutation **replaces** the entire option list. It assigns brand-new option IDs to every option (even ones whose name is unchanged). Every project item that had a value set in this field is now pointing at a dead option ID — silently blanked. There is no warning. There is no diff. You discover it when you look at the board the next day and 80 items have lost their Phase tag.

**Right:** Add new options via the **GitHub web UI** (Project → field → "+ Add option"). The web UI preserves existing option IDs because it's an additive mutation in a different code path.

If you absolutely must do it programmatically (CI):
1. Capture every item → option mapping for that field BEFORE the mutation.
2. Run the mutation.
3. Capture the new option IDs (the names map predictably).
4. Re-set the field on every previously-tagged item using the new option IDs.

This is a recovery dance, not a workflow. Avoid by using the UI.

## 3. NEVER use bash 3.2 `declare -A` (associative arrays) on macOS

**Wrong:**
```bash
declare -A OPT
OPT[phase-0]="7d9ecbf0"
OPT[phase-1]="e29075f7"
echo "${OPT[phase-0]}"
```

**Why it's wrong.** macOS ships bash 3.2 by default (the last GPLv2 release). `declare -A` was added in bash 4.0. Script fails with `declare: -A: invalid option`. Not an issue on Linux or if the user has Homebrew bash, but the script must not assume.

**Right:** Use a case statement function. It's slightly more verbose but works everywhere bash runs.

```bash
phase_opt() {
  case "$1" in
    phase-0) echo "7d9ecbf0" ;;
    phase-1) echo "e29075f7" ;;
    cross-cutting) echo "16638c31" ;;
    *) echo "" ;;
  esac
}
opt=$(phase_opt "phase-0")
```

Or — the lean pattern — emit `OPT_phase_0="7d9ecbf0"` shell-eval-able lines from `capture-project-ids.sh` and let the caller `eval` them, then look up via `eval echo \${OPT_${name}}`.

## 4. NEVER skip the gh `project` scope check

`gh auth login` does NOT include the `project` scope by default. The first `gh project` call in the bulk script will fail with a cryptic auth error halfway through, leaving partial state.

**Right:** Pre-flight with `scripts/check-gh-auth.sh`. Fix with:
```
gh auth refresh -s project
```

Or grant all required scopes upfront:
```
gh auth login --hostname github.com --git-protocol https --web --scopes "repo,project,read:org,workflow"
```

## 5. NEVER skip the rate-limit pre-flight on bulk runs

You'll discover the budget is empty halfway through 80 issues. Recovering means:
- Filtering the input file to "what failed",
- Waiting 30–60 minutes for refill,
- Hoping you don't hit the secondary content-creation throttle (~80 creates/min).

**Right:** Run `scripts/preflight-rate-limit.sh <issue_count>`. The script refuses to start if `graphql.remaining < count × 3`.

## 6. NEVER throttle below 3 seconds between issue creates

GitHub's secondary rate limit (the anti-abuse content-creation throttle) is roughly 80 creates per minute. With multiple GraphQL ops per issue, going faster than ~3s/issue trips it. The error is not the same as the primary limit and is harder to recover from cleanly.

**Right:** `sleep 3` after each issue, `sleep 5` on retry. The throttle is hardcoded into `bulk-create-issues.sh` for a reason — do not lower it.

## 7. NEVER assume the wiki repo exists

A new repo's wiki repo (`<repo>.wiki.git`) does not exist until the **first wiki page is created via the GitHub web UI**. `git clone` will fail with "Repository not found" and the error gives no hint why.

**Right:** Bootstrap the wiki by visiting `github.com/<owner>/<repo>/wiki`, clicking "Create the first page", saving any placeholder content. Then `git clone https://github.com/<owner>/<repo>.wiki.git` works.
