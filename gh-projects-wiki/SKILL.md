---
name: gh-projects-wiki
description: Bulk operations on GitHub Projects v2 boards and GitHub wikis using the gh CLI. Use when (1) creating 3 or more issues that need to land on a Projects v2 board with custom field values set, (2) setting up a new Projects v2 board with a custom single-select field, (3) bulk-writing or moving multiple pages to a GitHub wiki, or (4) any task that mentions "tag issues with phase/category/sprint", "auto-add to project", "wiki conventions", "set up project board", or "move docs from repo to wiki". Encodes the lean per-issue pattern (gh project item-add --jq .id) that avoids the GraphQL rate-limit blow-up caused by polling gh project item-list per issue.
---

# gh-projects-wiki

Bulk-friendly workflows for GitHub Projects v2 boards and GitHub wikis. Optimised to stay under the GraphQL rate limit (5,000 pts/hr) and the secondary content-creation abuse limit (~80 creates/min).

## When to use what

| Task | Approach |
|---|---|
| Add 1–2 issues with field tags | Use raw `gh` commands; this skill is overkill |
| **Create ≥3 issues with field tags on a Projects v2 board** | `scripts/bulk-create-issues.sh` |
| Set up a new Projects v2 single-select field | `scripts/setup-project-field.sh` |
| Capture project + field + option IDs for reuse in a session | `scripts/capture-project-ids.sh` |
| Bulk-write or move ≥3 wiki pages | See `references/wiki-bulk-write.md` (git-only, no API) |
| Move long-form `.md` from repo to wiki + leave a stub | See `references/wiki-bulk-write.md` "Stubbing" |

## Critical: read this before any bulk run

**Read `references/anti-patterns.md`.** It documents 7 specific anti-patterns that have failed previously, each with the failure mode and the right alternative. The most important:

- NEVER `gh project item-list` per iteration to translate an issue number → item ID. That query's GraphQL complexity scales with board size and burns the 5,000-pt/hr budget at ~80 issues. Use `gh project item-add --jq .id` instead — flat 2 GraphQL calls per issue regardless of board size.
- NEVER use `updateProjectV2Field` GraphQL to add or rename single-select options. It replaces all option IDs and silently blanks every item that had a value. Add options via the GitHub web UI.
- NEVER throttle below 3 seconds between issue creates. The secondary abuse limit is harder to recover from than the primary.

## Workflow: bulk-create issues with field tagging

1. **Pre-flight** (the script does this automatically; understand what it checks):
   - `scripts/check-gh-auth.sh` verifies `repo, project, read:org, workflow` scopes
   - `scripts/preflight-rate-limit.sh <count>` refuses if `graphql.remaining < count × 3`
   - If pre-flight fails, the script exits with a remediation hint

2. **Build the input file** (see `references/input-format.md` for the schema):
   ```json
   [
     {"title": "...", "body": "...", "field_value": "phase-0", "state": "closed"},
     {"title": "...", "body": "...", "field_value": "phase-5", "state": "open"}
   ]
   ```

3. **Run**:
   ```bash
   bash $CLAUDE_SKILL_DIR/scripts/bulk-create-issues.sh \
     --repo <owner/repo> \
     --project-number <N> \
     --project-owner <handle> \
     --field-name <FieldName> \
     --issues-file <path/to/issues.json>
   ```

4. **What the script does per issue** (the lean pattern):
   - `gh issue create -R <repo> --title ... --body ...` (creates the issue)
   - `gh project item-add <N> --owner <X> --url <issue_url> --format json --jq '.id'` (adds to project AND captures the item ID — the key insight; works even when project auto-add is enabled)
   - `gh project item-edit --id <ITEM_ID> --project-id ... --field-id ... --single-select-option-id ...` (sets the custom field)
   - `gh issue close <N>` if `state: "closed"` (for traceability of historical work)
   - `sleep 3` between issues (non-overridable)

   Total: 2 GraphQL calls per issue, flat cost regardless of board size.

## Workflow: set up a new project field

```bash
bash $CLAUDE_SKILL_DIR/scripts/setup-project-field.sh \
  <project_number> <project_owner> <field_name> "opt1,opt2,opt3"
```

The script refuses if the field already exists — protects against the `updateProjectV2Field` anti-pattern. To add options to an existing field, use the GitHub web UI.

## Workflow: bulk-write wiki pages

Wiki repos are plain git — no GitHub API budget consumed.

```bash
WIKI_DIR=$(mktemp -d)
git clone "https://github.com/<owner>/<repo>.wiki.git" "$WIKI_DIR/wiki"
cd "$WIKI_DIR/wiki"
# Write or copy pages...
git add -A
git -c user.name="..." -c user.email="..." commit -m "Bulk add: N pages"
git push origin master   # or main, check first
```

See `references/wiki-bulk-write.md` for: bootstrap (wiki repo doesn't exist until first page is created in UI), filename → URL slug rules, linking between wiki pages, and stubbing files moved from the main repo.

## Required gh scopes

`repo, project, read:org, workflow`. Default `gh auth login` does NOT include `project`. Fix:

```bash
gh auth refresh -s project
```

Or grant all upfront:

```bash
gh auth login --hostname github.com --git-protocol https --web --scopes "repo,project,read:org,workflow"
```

## Resolving paths

The skill's directory is `$CLAUDE_SKILL_DIR` when this skill is loaded. Scripts reference each other via `$(dirname "$0")` so they work from any working directory. Reference files are at `$CLAUDE_SKILL_DIR/references/`.

## When to load each reference

- `references/anti-patterns.md` — load before EVERY bulk run; non-negotiable
- `references/input-format.md` — load when constructing `issues.json`
- `references/wiki-bulk-write.md` — load when starting any wiki bulk-write or doc-move task
