# Wiki bulk-write — git-only, no API budget

GitHub wikis are git repos. Use git directly — no GitHub API calls means no rate-limit cost regardless of page count.

## Bootstrap (one-time, manual)

A new repo's wiki repo (`<owner>/<repo>.wiki.git`) **does not exist** until the first wiki page is created via the GitHub web UI. `git clone` will fail with "Repository not found" with no useful hint.

1. Visit `https://github.com/<owner>/<repo>/wiki`.
2. Click "Create the first page".
3. Save any placeholder content (you'll overwrite it).
4. The wiki git repo now exists.

## Clone

```bash
WIKI_DIR=$(mktemp -d)
cd "$WIKI_DIR"
git clone "https://github.com/<owner>/<repo>.wiki.git" wiki
cd wiki
```

The default branch is `master` for older wikis, `master` or `main` depending on when bootstrapped. Check before pushing.

## Page filename → URL slug

GitHub wiki maps filename to URL with these rules:
- Strip `.md` extension
- Spaces in filename → hyphens in URL (no transform needed if the filename already uses hyphens)
- Title case preserved (URLs are case-sensitive on the wiki, except for the default `Home`)
- Special characters (em-dashes, parentheses) survive but get URL-encoded; **prefer ASCII filenames**

Recommended naming: `Title-With-Hyphens.md` → `https://github.com/<owner>/<repo>/wiki/Title-With-Hyphens`.

## Bulk write pattern

```bash
# Write or copy all pages
for src in /path/to/source/*.md; do
  cp "$src" "$(basename "$src")"
done

# Or write programmatically
cat > Glossary.md <<'EOF'
# Glossary
...
EOF
```

## Commit + push

```bash
git add -A
git -c user.name="Your Name" -c user.email="you@example.com" commit -m "Bulk add: 24 reference pages

- Glossary, ATO source map, ADRs, dev standards, ..."
git push origin master   # or main
```

If `user.name` / `user.email` aren't set globally, the `-c` flags above set them just for this commit.

## Linking between wiki pages

Inside any wiki page, link to another with markdown link syntax pointing to the page name (no path prefix, no `.md` extension):

```markdown
See [Glossary](Glossary) for term definitions.
See [ADR-001 — Cloudflare-native stack](ADR-001-Cloudflare-native-stack).
```

## Linking from wiki to repo files

Use absolute github.com URLs:

```markdown
The PDFs live in [`0-docs/ato-reference/`](https://github.com/<owner>/<repo>/tree/main/0-docs/ato-reference).
```

## Don't put binaries on the wiki

The wiki repo is small and not optimised for binaries. Keep PDFs, images, and videos in the main repo and link to them by absolute URL. Only `.md` content belongs on the wiki.

## Stubbing a moved file in the main repo

When you move a long-form `.md` from the main repo (e.g. `0-docs/plans/implementation-plan.md`) to the wiki, replace the original with a one-line redirect stub so old links don't 404:

```markdown
# Implementation plan — moved to wiki

→ **https://github.com/<owner>/<repo>/wiki/Implementation-plan**

This stub remains so existing links resolve to a redirect rather than a 404.
```

Don't delete the original entirely — commit history references will rot otherwise.
