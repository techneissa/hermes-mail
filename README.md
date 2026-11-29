<div align="center">

<img src="design/app-icons/flight-9/09i-right-2.png" alt="Hermes Mail app icon: a dark envelope with a wine-red wax seal and orange wings" width="160">

# Hermes Mail

A fast, private mail client for Mac, iPad and iPhone.<br>
A Rust mail engine under a native SwiftUI app.

[![Licence: AGPL-3.0-only](https://img.shields.io/badge/licence-AGPL--3.0--only-1e1b33)](LICENSE)
[![Platform: macOS, iPadOS, iOS](https://img.shields.io/badge/platform-macOS%20%C2%B7%20iPadOS%20%C2%B7%20iOS-1e1b33?logo=apple&logoColor=white)](#building)
[![Rust](https://img.shields.io/badge/engine-Rust-f26b3a?logo=rust&logoColor=white)](vendor/flectar-mail-core)
[![SwiftUI](https://img.shields.io/badge/app-SwiftUI-f26b3a?logo=swift&logoColor=white)](app)
[![Status: early development](https://img.shields.io/badge/status-early%20development-8c2a45)](https://github.com/techneissa/hermes-mail/milestones)

[Features](#features) · [Privacy](#privacy) · [Building](#building) · [Layout](#layout) · [Credits](#credits) · [Licence](#licence)

</div>

---

> [!NOTE]
> Hermes Mail is in early development and not ready for daily use. You can already add iCloud, Gmail and other IMAP accounts, read mail and send plain-text mail. Progress is tracked in the [milestones](https://github.com/techneissa/hermes-mail/milestones).

## Features

| | Now | Planned |
| --- | --- | --- |
| **Accounts** | iCloud, Gmail and other IMAP accounts with app passwords | Live mail, notifications, Outlook sign-in, per-account fetch rules |
| **Reading** | Locked-down reader with inline images | Conversation view, sender logos, dark-mode mail, sign-in codes |
| **Clearing mail** | | Triage with undo and redo, search as you type, filter chips you can customise, split inbox tabs, screener, snooze, tags, colour flags, rules |
| **Writing** | Plain-text compose | Formatting, drafts, undo send, send later, snippets, signatures |
| **Getting around** | Sidebar with all-accounts mailboxes | A command palette, a shortcut for every action, key presets and your own keys |
| **AI** | | Summaries, questions about your mail, drafts in your style and agent access, from the model you choose; off by default |
| **Devices** | Mac | iPad and iPhone, from the same app |

## Privacy

- **Remote content is blocked.** Images and other remote content load per message, only when you ask.
- **The reader runs no scripts.** Mail renders with JavaScript off, and links open in your browser.
- **No tracking unless you turn it on.** Read-receipt requests are off by default and set per message.
- **AI will be off until you pick a provider.** On-device, local models (Ollama, LM Studio) or an API. The AI reads and drafts; nothing it prepares is sent until you review it.
- **Your mail stays on your devices.** No Hermes account: the app talks to your own mail servers.

## Building

Needs a Mac with Xcode, Rust (stable), [XcodeGen](https://github.com/yonaskolb/XcodeGen) and [just](https://github.com/casey/just).

```sh
just run          # build the Rust bridge and the app, then launch it
just test         # the bridge's tests
just install      # release build into /Applications
```

To try it without a real account, `just dev-mail` starts a local test mail server (Docker) with sample mail, and `just run-test` opens the app against it on a throwaway profile.

## Layout

| Path | What it is |
| --- | --- |
| [`vendor/flectar-mail-core`](vendor/flectar-mail-core) | The mail engine (IMAP, JMAP, Gmail, Microsoft, SMTP, SQLite store), pinned to an upstream commit |
| [`vendor/jmap-client`](vendor/jmap-client) | Upstream's patched JMAP client library, which the engine needs |
| [`crates/hermes-ffi`](crates/hermes-ffi) | The UniFFI bridge the app calls: async functions and an event stream |
| [`crates/uniffi-bindgen`](crates/uniffi-bindgen) | Generates the Swift bindings from the bridge |
| [`app`](app) | The SwiftUI app for Mac, iPad and iPhone |
| [`scripts/dev`](scripts/dev) | The local test mail server and its sample mail |

## Credits

Hermes Mail is **based on [Flectar Mail](https://github.com/flectar/mail)**. Its mail engine is Flectar Mail's `flectar-mail-core` crate, vendored in [`vendor/flectar-mail-core`](vendor/flectar-mail-core) with a few changes listed in its [`UPSTREAM.md`](vendor/flectar-mail-core/UPSTREAM.md). Hermes Mail is not produced, sponsored or supported by Flectar.

## Licence

GNU Affero General Public License, version 3 only. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
