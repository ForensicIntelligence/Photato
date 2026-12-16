#!/usr/bin/env bash
# Installs lightweight git hooks in Photato that queue approved `main` commits
# for automatic Swift -> Rust porting into Russet.
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
HOOKS_DIR="$REPO_ROOT/.git/hooks"
SYNC_SCRIPT="/Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py"

cat > "$HOOKS_DIR/post-commit" <<'EOF'
#!/usr/bin/env bash
# Photato -> Russet sync hook: enqueue commits landing on `main`.
branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
if [[ "$branch" == "main" && -x "/Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py" ]]; then
  sha="$(git rev-parse HEAD)"
  /usr/bin/env python3 /Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py enqueue "$sha" >/dev/null 2>&1 || true
  echo "[russet-sync] Queued Photato main@${sha:0:7} for Rust port to Russet."
fi
EOF

cat > "$HOOKS_DIR/post-merge" <<'EOF'
#!/usr/bin/env bash
# Photato -> Russet sync hook: enqueue merged commits landing on `main`.
branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
if [[ "$branch" == "main" && -x "/Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py" ]]; then
  if git rev-parse --verify ORIG_HEAD >/dev/null 2>&1; then
    for sha in $(git rev-list --reverse --first-parent ORIG_HEAD..HEAD); do
      /usr/bin/env python3 /Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py enqueue "$sha" >/dev/null 2>&1 || true
      echo "[russet-sync] Queued merged Photato main@${sha:0:7} for Rust port to Russet."
    done
  else
    sha="$(git rev-parse HEAD)"
    /usr/bin/env python3 /Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py enqueue "$sha" >/dev/null 2>&1 || true
    echo "[russet-sync] Queued Photato main@${sha:0:7} for Rust port to Russet."
  fi
fi
EOF

cat > "$HOOKS_DIR/post-rewrite" <<'EOF'
#!/usr/bin/env bash
# Photato -> Russet sync hook: enqueue rewritten HEAD on `main`.
branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
if [[ "$branch" == "main" && -x "/Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py" ]]; then
  sha="$(git rev-parse HEAD)"
  /usr/bin/env python3 /Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py enqueue "$sha" >/dev/null 2>&1 || true
  echo "[russet-sync] Queued rewritten Photato main@${sha:0:7} for Rust port to Russet."
fi
EOF

chmod +x "$HOOKS_DIR/post-commit" "$HOOKS_DIR/post-merge" "$HOOKS_DIR/post-rewrite"
echo "Installed Photato -> Russet sync hooks in $HOOKS_DIR (target: $SYNC_SCRIPT)"
