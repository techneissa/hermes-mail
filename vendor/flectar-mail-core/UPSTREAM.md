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

(none yet)

## Updating

1. Clone upstream at the new commit.
2. Replace `src/`, `tests/`, `examples/`, `build.rs` and `Cargo.toml` with the
   upstream files, then re-apply each `vendor:` commit (`git cherry-pick` or
   `git show <commit> | git apply -3`).
3. Compare upstream's `[workspace.dependencies]` with the root `Cargo.toml`.
4. Update the commit above.
