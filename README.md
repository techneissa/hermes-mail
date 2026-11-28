# Hermes Mail

A native macOS email client: a Rust mail engine under a SwiftUI interface.

Hermes Mail is **based on [Flectar Mail](https://github.com/flectar/mail)**. Its
mail engine is Flectar Mail's `flectar-mail-core` crate, vendored in
[`vendor/flectar-mail-core`](vendor/flectar-mail-core) with a few small
changes listed in its [`UPSTREAM.md`](vendor/flectar-mail-core/UPSTREAM.md).
Hermes Mail is not produced, sponsored, or supported by Flectar.

Status: an early spike. Not ready for use.

## Layout

| Path | What it is |
| --- | --- |
| `vendor/flectar-mail-core` | The mail engine (IMAP, JMAP, Gmail, Microsoft, SMTP, SQLite store), pinned to an upstream commit |
| `vendor/jmap-client` | Upstream's patched JMAP client library, which the engine needs |
| `crates/hermes-ffi` | The UniFFI bridge the app calls: async functions and an event stream |
| `crates/uniffi-bindgen` | Generates the Swift bindings from the bridge |
| `app/` | The SwiftUI macOS app |

## Building

Needs Rust (stable), Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
and [just](https://github.com/casey/just).

```
just run      # build the Rust bridge and the app, then launch it
just test     # the bridge's tests
```

## Licence

GNU Affero General Public License, version 3 only. See [LICENSE](LICENSE) and
[NOTICE](NOTICE).
