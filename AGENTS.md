# Hermes Mail

A mail client for Mac, iPad and iPhone, built first for techneissa's own use: one SwiftUI app on a Rust mail engine (Flectar Mail's core, vendored). iCloud, Gmail, Outlook.com and other IMAP accounts; AI features later (on-device, local models through Ollama or LM Studio, or an API). Keep the Rust core and `crates/hermes-ffi` platform-neutral; AppKit-only and UIKit-only code sits behind its own types. Swift sees the engine only through the bridge, so any engine part can later be replaced without touching the app.

Work is tracked as one issue per feature area per phase, with that area's checklist; each phase is a GitHub milestone.

## Layout

- `vendor/flectar-mail-core`: the engine, pinned to an upstream commit. Its `UPSTREAM.md` names the commit and lists every Hermes patch.
- `vendor/jmap-client`: upstream's patched `jmap-client`, which the engine needs; root `[patch.crates-io]` points at it.
- `crates/hermes-ffi`: the UniFFI bridge. Swift sees only its records and enums, never the core's models.
- `crates/uniffi-bindgen`: the bindings generator, kept out of the app's dependency graph.
- `app/`: the SwiftUI app. `project.yml` is the source; `Hermes.xcodeproj`, `Generated/` and `build/` are generated and gitignored.
- `scripts/dev/`: a local Dovecot plus SMTP sink with sample mail, for testing without real accounts.

## Commands

| Recipe | Job |
| --- | --- |
| `just run` | Debug build of bridge and app, then launch |
| `just build [debug\|release]` | Build without launching |
| `just install` | Release build into `/Applications` |
| `just test` | The bridge's tests |
| `just dev-mail` | Start the local Dovecot (Docker) and SMTP sink, reseed sample mail |
| `just run-test` | Debug app on a throwaway profile against `just dev-mail` |
| `just clean` | Remove build output |

Build times on an Apple silicon Mac (measured): cold debug build about 2 min; rebuild with no change, or one Swift file changed, 3 s; a bridge change 5 s debug, 35 s release. A rebuild with nothing changed must stay a no-op: `scripts/app.sh` keeps an empty `.env` at the root (the engine's build script watches it, and Cargo rebuilds the engine when a watched file is missing), copies bindings only when they changed, and regenerates the Xcode project only when its spec or file list changed.

CI (`.github/workflows/ci.yml`) runs on every pull request and push to `main`, on macOS 26: `rust` (format, clippy with warnings as errors, and the bridge's tests) and `app` (an unsigned debug build, `HERMES_SIGN=none`). A pull request runs only the jobs its files can affect (`scripts/ci/scope.sh`); notes-only changes run none. `ci-ok` is the one check that sums up a run. Only `main` writes the build caches. Actions are pinned to commits and updated monthly by Dependabot.

Output goes through `scripts/lib/cli-ui.sh`; `NO_COLOR=1` and `NO_LIVE=1` for logs. `scripts/app.sh` signs with the first Apple Development certificate in the keychain (`HERMES_SIGN_IDENTITY` picks another), else a self-signed identity kept in `.signing/`. Keychain "Always Allow" survives rebuilds only with the team-ID certificate.

Test profile: `HERMES_PROFILE_DIR` moves the store and the Keychain service (`<bundle id>.profile.<dir name>`); debug builds in a profile also read `HERMES_DEV_ACCOUNT`. `FLECTAR_MAIL_TLS_INSECURE=1` accepts the test server's self-signed certificate, in debug builds only; set it only for that server.

## Vendored core

- Change the core only when the bridge cannot do the job. Each change is its own commit with the subject prefix `vendor:` and a line in `UPSTREAM.md`.
- Product identifiers the core shows to servers, recipients or the OS live in `src/brand.rs`.
- The root `Cargo.toml` `[workspace.dependencies]` mirrors upstream's; compare them on every update.
- Run the core's tests for the modules a patch touches. Its Dovecot, Stalwart and other end-to-end suites run only when techneissa asks.

## Name, licence, credit

- AGPL-3.0-only. README and `NOTICE` say "based on Flectar Mail" with a link; keep upstream's licence files and notices.
- Flectar's trademark policy holds: Flectar's name, icon, `com.flectar.*` identifiers and Flectar's OAuth client IDs never appear in what Hermes ships or sends. Bundle id: `io.github.techneissa.HermesMail`.
- Hermes registers its own OAuth apps; the client IDs are entered in Settings → Sign-In and stored in the core's settings.

## Reader

Message HTML renders in `WKWebView` with content JavaScript off, a non-persistent data store, a content rule list that blocks every load except `about:`, `data:` and `cid:`, and a page CSP behind it. Remote content loads per message after the user asks. Links open in the default browser; nothing navigates inside the view. If the rule list fails to compile, the reader loads nothing.

## Secrets and privacy

- Passwords and tokens are typed into the app's account sheet and go to the Keychain through the core. Agents never ask for one in chat.
- This repo, its issues and its PRs are public: no names, addresses, home paths, account data or credentials in any file, commit, issue or PR. Secrets are never tracked.
- Tests, and every screenshot or recording in the repo, an issue, a PR or a comment, use generated mail only: a throwaway profile (`HERMES_PROFILE_DIR`) and `just dev-mail`. Never show a real inbox, account, address, sender, subject or message.
- Releases wait for techneissa.
