# Upstream

This directory is a copy of `crates/flectar-mail-core` from Flectar Mail.

- Repository: https://github.com/flectar/mail
- Commit: `61695393b3971acc3bd09a53e763c83e07b01f7c` (2026-10-20)
- Licence: AGPL-3.0-only. `LICENSE` and `LICENSING.md` are copied unchanged
  from the upstream repository root.

The copy is vendored rather than pulled as a git dependency: Hermes must change
a few product identifiers (see below) and needs builds that do not depend on
upstream's repository staying reachable. The crate builds unchanged against
Hermes's workspace dependencies, which mirror upstream's root `Cargo.toml`.

## Hermes changes

Every change to this copy is a separate commit whose subject starts with
`vendor:`. List them with:

```
git log --oneline -- vendor/flectar-mail-core
```

Keep this list in step with those commits.

- **Hermes product identifiers.** `src/brand.rs` holds the name, user agent,
  iCalendar PRODID and slug; the IMAP `ID`, every HTTP client, MIME
  boundaries, event and vCard UIDs, database file names (`mail.db`,
  `calendar.db`, `files.db`) and DB thread names use it. The submission-id
  header on sent mail is `X-Hermes-Submission-ID`. Unchanged on purpose:
  auto-label keywords (`FlectarMailAuto*`, local database keys never sent to
  a server), the snapshot format tag, upstream's env var names, and the
  desktop keychain store in `accounts/credentials/system.rs` (Hermes injects
  its own store, so that code never runs).
- **Named missing-credential error.** `CoreError::missing_credential()` and
  `is_missing_credential()` replace the bare `"no stored credential"` string
  check in `oauth/tokens.rs`, so host credential stores can return it.

## Updating

1. Clone upstream at the new commit.
2. Replace `src/`, `tests/`, `examples/`, `build.rs` and `Cargo.toml` with the
   upstream files, then re-apply each `vendor:` commit (`git cherry-pick` or
   `git show <commit> | git apply -3`).
3. Compare upstream's `[workspace.dependencies]` with the root `Cargo.toml`.
4. Update the commit above.
