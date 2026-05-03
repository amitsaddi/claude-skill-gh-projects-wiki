# gh-projects-wiki — a Claude Code skill

Bulk operations on **GitHub Projects v2 boards** and **GitHub wikis** using the `gh` CLI, optimised to stay under GitHub's GraphQL rate limit (5,000 pts/hr) and the secondary content-creation abuse limit (~80 creates/min).

## Why this exists

GitHub Projects v2 is GraphQL-only. The naive bulk pattern — `gh issue create` → `gh project item-list` to find the new item ID → `gh project item-edit` to set a custom field — burns the GraphQL budget at around **80 issues** because `item-list` returns every item with every field value, and its complexity points scale with board size.

The lean pattern this skill encodes uses `gh project item-add --jq .id` to capture the new item ID inline (no `item-list` poll), making it **2 GraphQL calls per issue regardless of board size**.

## What it does

- **Bulk-create issues** with custom single-select field values set, optionally closed-on-creation for historical traceability
- **Set up project fields** (single-select) safely, refusing to mutate an existing field (which silently blanks all its values)
- **Bulk-write wiki pages** via plain git (no GitHub API, no rate-limit cost)
- **Pre-flight checks** for required `gh` scopes (`repo, project, read:org, workflow`) and rate-limit budget

Auth scopes the script needs:
```bash
gh auth login --hostname github.com --git-protocol https --web --scopes "repo,project,read:org,workflow"
```

## Install

### Option 1 — Install from this repo (recommended)

```bash
git clone https://github.com/amitsaddi/claude-skill-gh-projects-wiki.git
cp -R claude-skill-gh-projects-wiki/gh-projects-wiki ~/.claude/skills/
```

Restart Claude Code to pick up the new skill.

### Option 2 — Install from packaged `.skill` bundle

```bash
# Download the bundle from the latest release
unzip gh-projects-wiki.skill -d ~/.claude/skills/
```

The `.skill` file is a zip with `.skill` extension.

## Usage

Once installed, Claude Code detects the skill automatically when you ask things like:
- *"Create 50 issues from this list and tag each with a Phase field on my project board"*
- *"Set up my project board with a Status field with options Backlog/In progress/Done"*
- *"Move these 10 docs from `0-docs/` to the wiki and stub the originals"*
- *"Bulk-add wiki pages for our glossary, ADRs, and runbooks"*

You can also invoke the scripts directly:

```bash
# Bulk-create issues with field tagging
bash ~/.claude/skills/gh-projects-wiki/scripts/bulk-create-issues.sh \
  --repo owner/repo \
  --project-number 8 \
  --project-owner your-handle \
  --field-name Phase \
  --issues-file /path/to/issues.json
```

See [`examples/issues.json`](examples/issues.json) for the input file format.

## Folder structure

```
gh-projects-wiki/
├── SKILL.md                          # core workflow + decision tree
├── scripts/
│   ├── check-gh-auth.sh              # verify required scopes
│   ├── preflight-rate-limit.sh       # refuse if budget too low
│   ├── setup-project-field.sh        # create single-select field
│   ├── capture-project-ids.sh        # one-shot: project + field + option IDs
│   └── bulk-create-issues.sh         # the lean per-issue pattern, throttled
└── references/
    ├── anti-patterns.md              # 7 things to NEVER do, with reasoning
    ├── input-format.md               # issues.json schema
    └── wiki-bulk-write.md            # clone + commit + push workflow
```

## Anti-patterns this skill blocks

- **NEVER** poll `gh project item-list` per iteration. Use `gh project item-add --jq .id` instead.
- **NEVER** mutate an existing `updateProjectV2Field` to add options. Replaces all option IDs and silently blanks every value.
- **NEVER** use bash 3.2 `declare -A` (associative arrays). macOS default bash is 3.2.
- **NEVER** throttle below 3s between issue creates.
- **NEVER** assume the wiki repo exists before bootstrap (visit `/wiki` in the UI to create the first page).

See `gh-projects-wiki/references/anti-patterns.md` for full reasoning on each.

## Requirements

- `gh` CLI ≥ 2.30 (Projects v2 support)
- `jq` (parses input file + extracts JSON fields)
- `git` (for wiki workflow)
- bash 3.2+ (default macOS bash works; no `declare -A`)

## License

[MIT](LICENSE) — use, modify, redistribute freely. Attribution welcome but not required.

## Contributions

Issues + PRs welcome. The skill is intentionally narrow (Projects v2 + wiki bulk ops); related-but-separate concerns (label management, milestone management, release automation) belong in their own skills.

## Background

Built after burning 5,000 GraphQL points creating ~80 issues with the naive `item-list` polling pattern. Documented in `gh-projects-wiki/references/anti-patterns.md` so the lesson outlives any one project.
