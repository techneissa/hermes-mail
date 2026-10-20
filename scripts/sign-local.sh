#!/usr/bin/env bash
# Sign a built .app with one stable, self-signed local identity.
#
# Usage: scripts/sign-local.sh path/to/App.app
#
# macOS keeps privacy answers (folder access, Accessibility, Screen
# Recording and the rest of TCC) per signing identity. An ad hoc signature
# changes with every build, so every build asks again. This signs with the
# same identity every time, so each answer is asked for once.
#
# The identity lives in its own keychain file, `.signing/dev.keychain-db`
# under the current directory (the repo root), never in the login keychain
# and never on the keychain search list. It is made on first use.
#
# Prints "signed", or "signed with a new local identity" on first use, for
# a step summary. Errors go to stderr with exit 1.
#
# SIGN_IDENTITY   certificate name; default "<CFBundleName> Development"
# SIGN_KEYCHAIN   keychain file; default .signing/dev.keychain-db
set -euo pipefail

APP="${1:?usage: sign-local.sh path/to/App.app}"
[[ -d "$APP" ]] || { echo "sign-local: no bundle at $APP" >&2; exit 1; }

NAME="$(/usr/libexec/PlistBuddy -c 'Print CFBundleName' "$APP/Contents/Info.plist" 2>/dev/null || basename "$APP" .app)"
IDENTITY="${SIGN_IDENTITY:-$NAME Development}"
KEYCHAIN="${SIGN_KEYCHAIN:-.signing/dev.keychain-db}"
# security and codesign need an absolute path.
[[ "$KEYCHAIN" == /* ]] || KEYCHAIN="$PWD/$KEYCHAIN"
# Guards only this local keychain, which holds nothing but the key below.
PASSWORD="local-dev-signing"

note="signed"
if [[ ! -f "$KEYCHAIN" ]]; then
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    mkdir -p "$(dirname "$KEYCHAIN")"
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 \
        -keyout "$work/key.pem" -out "$work/cert.pem" -subj "/CN=$IDENTITY" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=critical,codeSigning" \
        -addext "basicConstraints=critical,CA:false" >/dev/null 2>&1
    /usr/bin/openssl pkcs12 -export -name "$IDENTITY" -passout "pass:$PASSWORD" \
        -inkey "$work/key.pem" -in "$work/cert.pem" -out "$work/identity.p12" >/dev/null 2>&1
    security create-keychain -p "$PASSWORD" "$KEYCHAIN" >/dev/null
    security set-keychain-settings "$KEYCHAIN"
    security unlock-keychain -p "$PASSWORD" "$KEYCHAIN" >/dev/null
    security import "$work/identity.p12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign >/dev/null
    # Lets codesign use the key without a password dialog.
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASSWORD" "$KEYCHAIN" >/dev/null
    note="signed with a new local identity"
else
    security unlock-keychain -p "$PASSWORD" "$KEYCHAIN" >/dev/null 2>&1
fi

# Entitlements, such as a Debug build's get-task-allow, are kept.
if ! codesign --force --deep --preserve-metadata=entitlements \
    --keychain "$KEYCHAIN" --sign "$IDENTITY" "$APP" >/dev/null 2>&1; then
    echo "sign-local: codesign failed for $APP" >&2
    exit 1
fi
echo "$note"
