# issues.json input format for `bulk-create-issues.sh`

A JSON array of issue objects. Each object describes one issue to create.

## Fields

| Field | Type | Required | Notes |
|---|---|---|---|
| `title` | string | yes | Issue title. Convention: `step: <action>` for atomic deliverables |
| `body` | string | yes | Issue body (markdown). Multi-line supported via `\n` in JSON |
| `field_value` | string | no | Option name (not ID) for the custom field. Must match an existing option exactly. Omit to leave the field unset |
| `state` | string | no | `"open"` (default) or `"closed"` (closed-on-creation for traceability) |

## Schema example

```json
[
  {
    "title": "step: scaffold repo directory layout",
    "body": "Create app/, domains/, infrastructure/, shared/, components/, lib/, fixtures/, tests/.\n\nSee: https://example.com/wiki/Implementation-plan",
    "field_value": "phase-1",
    "state": "closed"
  },
  {
    "title": "step: AI-generate Tier A rule files + tests",
    "body": "For each Tier A rule in catalog: generate rule file + co-located test.",
    "field_value": "phase-5",
    "state": "open"
  },
  {
    "title": "step: untagged exploration item",
    "body": "Sometimes you want it on the board without a phase.",
    "state": "open"
  }
]
```

## Tips for generating the file

- Construct the array in-memory (Claude can do this directly), then write to a temp path.
- For bodies with embedded markdown links / code blocks, JSON-escape correctly: `"body": "...code: `gh issue create`..."` becomes `"body": "...code: \`gh issue create\`..."` (escape backticks if surrounded by them in the JSON; in practice JSON only escapes `"` and `\` and control chars, so backticks pass through).
- Validate the file before invoking the script: `jq 'length' issues.json` should print the expected count.

## State semantics

`state: "closed"` is for **historical traceability** — recording work that's already done so the board reflects history. The script:
1. Creates the issue (open by default)
2. Adds it to the project
3. Sets the field value
4. Closes the issue with `--reason completed`

This order matters: the project add + field set must happen while the issue is open, otherwise some `gh` paths trip on closed-issue handling.
