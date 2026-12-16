---
trigger: always_on
description: Automatically port approved Photato main commits to Russet (Rust) after committing or merging to main.
---

# Photato `main` → Russet (Rust) Sync Rule

Swift (`Photato`) is the primary implementation, and **Russet** (`/Users/johnczlonka/Developer/notadobe/Russet`) is its cross-platform Rust mirror.

Whenever the user approves a commit, merge, or promotion onto **`Photato` `main`** (e.g., committing directly on `main`, fast-forwarding `main` from `development`, or merging `development` into `main`):

1. Do **not** port unapproved work-in-progress commits that exist only on `development`.
2. As soon as `Photato` `main` advances, immediately activate and follow the `sync-to-russet` skill (`.agents/skills/sync-to-russet/SKILL.md`):
   - Check pending commits via `python3 /Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py status`.
   - Inspect each pending commit (`russet_sync.py inspect <sha>`) and port all portable Swift/Metal/API/Web-Studio changes idiomatically into the corresponding Rust crates in `/Users/johnczlonka/Developer/notadobe/Russet`.
   - Preserve Photoshop 27.2.0 pixel-calibration math and add/update Rust unit tests.
   - Run `python3 /Users/johnczlonka/Developer/notadobe/Russet/scripts/russet_sync.py verify` (`cargo clippy --workspace --all-targets -- -D warnings` + `cargo test --workspace`) as a hard gate before committing.
   - Update `SYNC_STATE.json` via `russet_sync.py record <sha>`, commit to `Russet` `main` with `Ported-From: ForensicIntelligence/Photato@<full_sha>`, and push to `origin main`.
3. Report both the `Photato` `main` commit SHA and the corresponding `Russet` `main` commit SHA (with Rust test results) in your reply.
