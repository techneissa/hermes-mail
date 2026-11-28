# Upstream

This directory is Flectar Mail's patched copy of `jmap-client` 0.4.2, taken
unchanged from `crates/jmap-client` of https://github.com/flectar/mail at the
commit named in `../flectar-mail-core/UPSTREAM.md`. The root `Cargo.toml`
patches crates.io's `jmap-client` with it.

- Source: the published `jmap-client` 0.4.2 archive (revision and checksum in
  `patches/upstream.json`), from https://github.com/stalwartlabs/jmap-client.
- Licence: Apache-2.0 OR MIT (`LICENSE-APACHE`, `LICENSE-MIT`).
- Changes: the three patches in `patches/`, all Flectar Mail's.
  `0001-proxy.patch` adds `ClientBuilder::proxy` and passes the proxy to every
  HTTP client the crate builds; `0002-tls.patch` adds
  `ClientBuilder::tls_config` for a rustls configuration; `0003-no-gzip.patch`
  turns off response decompression, so a small compressed response cannot
  unpack into an unbounded one.

The core calls `proxy` and `tls_config` when it connects a JMAP account, so it
does not build against crates.io's `jmap-client`.

## Updating

Copy `crates/jmap-client` and `patches/jmap-client/*.patch` and
`upstream.json` from the same upstream commit as the core, leaving out
`.github` and `CNAME`. Drop this directory and the root `[patch.crates-io]`
entry once a `jmap-client` release takes a proxy, a TLS configuration and
uncompressed responses, and the core no longer needs the patch.
