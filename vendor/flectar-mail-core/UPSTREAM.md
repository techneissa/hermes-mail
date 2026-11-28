# Upstream

This directory is a copy of `crates/flectar-mail-core` from Flectar Mail.

- Repository: https://github.com/flectar/mail
- Commit: `0f96f16a6a8e483c511179fa9500616d91540f46` (2026-11-28)
- Licence: AGPL-3.0-only. `LICENSE` and `LICENSING.md` are copied unchanged
  from the upstream repository root.

The copy is vendored rather than pulled as a git dependency: Hermes must change
a few product identifiers (see below) and needs builds that do not depend on
upstream's repository staying reachable. It builds against Hermes's workspace
dependencies, which mirror upstream's root `Cargo.toml`, and against
upstream's patched `jmap-client`, vendored in `../jmap-client` (see its
`UPSTREAM.md`).

## Hermes changes

Every change to this copy is a separate commit whose subject starts with
`vendor:`. List them with:

```
git log --oneline -- vendor/flectar-mail-core
```

Keep this list in step with those commits.

- **Hermes product identifiers.** `src/brand.rs` holds the name, user
  agents, iCalendar PRODID and slug. The IMAP `ID` and pre-login CAPABILITY
  tag, every HTTP client the core builds (including the Gmail API's gzip
  agent, autoconfig, translation, Nextcloud, Google Drive and OneDrive links), MIME and Gmail batch boundaries, the
  read-receipt `Reporting-UA`, the in-memory STARTTLS greeting, the
  server-side Sieve script name and header, event UIDs, the signature layout
  class, database file names (`mail.db`, `calendar.db`, `files.db`), DB
  thread names, the OAuth loopback page and user-facing messages use it. The
  submission-id header on sent mail is `X-Hermes-Submission-ID`. Unchanged
  on purpose: auto-label keywords (`FlectarMailAuto*`) and other local
  database keys, the snapshot and account-backup format tags, HTML class
  names of embedded messages (local display only), the files service's
  WebDAV property namespace (`urn:flectar:files`; Hermes has no files
  feature), upstream's env var names, test fixtures, and the desktop keychain
  and sealed-file stores in `accounts/credentials/` (Hermes injects its own
  store, so that code never runs). The stored Google token marker
  `flectar-platform-google-v1:` stays: it is local and Hermes's Gmail uses
  an app password. The SMTP `EHLO` name stays `localhost` as before (it names
  no device and no product). Not branded: JMAP sessions send jmap-client's
  own `jmap-client/<version>` agent, and JMAP discovery and the files
  transport send none. Before AI sorting is exposed, rename the
  `FlectarMailAuto*` keywords: label keywords can be written to the server
  as IMAP keywords.
- **Named missing-credential error.** `CoreError::missing_credential()` and
  `is_missing_credential()` replace the bare `"no stored credential"` string
  checks in `accounts/credentials.rs` and `accounts/credentials/migrating.rs`,
  so host credential stores can return it.
- **Flectar Mail Sync cut.** The `flectar-mail-sync-client` and
  `flectar-mail-sync-crypto` git dependencies (and `hostname`, used only by
  sync) are gone from `Cargo.toml`; `src/device_sync/` and the
  `device_sync_e2e` and `protected_shared_send` tests are deleted. A feature
  flag would not do: Cargo fetches optional git dependencies to resolve the
  lockfile even with the feature off. `src/device_sync.rs` gives the rest of
  the core what it calls, each as upstream behaves with sync off; the cut
  leaves `lib.rs` and `events.rs` alone. The sync tables still come from upstream's
  migrations and stay empty.

## Updating

1. Clone upstream at the new commit.
2. Replace `src/`, `tests/`, `examples/`, `build.rs` and `Cargo.toml` with the
   upstream files and commit that copy alone.
3. Re-apply each `vendor:` commit (`git show <commit> | git apply -3`). Where
   upstream rewrote the code, redo the change by hand: for identifiers, search
   `src/` and `tests/` for `flectar` and `Flectar`. For sync, delete
   `src/device_sync/` and the two tests again and match `src/device_sync.rs`
   to what the core still calls.
4. Compare upstream's root `Cargo.toml` with Hermes's: `[workspace.dependencies]`,
   the `jmap-client` entry in `[patch.crates-io]`, and `.cargo/config.toml`
   (`LIBSQLITE3_FLAGS`). Update `../jmap-client` from the same commit.
5. Match `crates/hermes-ffi`'s `rusqlite` to the core's (one SQLite links).
6. Update the commit above.
