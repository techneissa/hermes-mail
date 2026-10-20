#!/usr/bin/env bash
# Build, run or install the Hermes app.
# Usage: scripts/app.sh build|run|install [debug|release]
#   build    Rust bridge + Swift bindings + Xcode project + .app
#   run      build, quit the running copy, launch the new one
#   install  release build copied to /Applications
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export UI_REPO_ROOT="$ROOT"
# shellcheck source=lib/cli-ui.sh
source "$ROOT/scripts/lib/cli-ui.sh"

ACTION="${1:?usage: app.sh build|run|install [debug|release]}"
PROFILE="${2:-debug}"
[[ "$ACTION" == install ]] && PROFILE=release
case "$PROFILE" in
    debug) CARGO_FLAGS=(); CONFIG=Debug ;;
    release) CARGO_FLAGS=(--release); CONFIG=Release ;;
    *) ui_err "profile must be debug or release, not $PROFILE"; exit 2 ;;
esac

GEN="$ROOT/app/Generated"
DERIVED="$ROOT/app/build"
APP="$DERIVED/Build/Products/$CONFIG/Hermes.app"

case "$ACTION" in
    build) UI_TOTAL_STEPS=4 ;;
    run | install) UI_TOTAL_STEPS=5 ;;
    *) ui_err "unknown action $ACTION"; exit 2 ;;
esac
ui_banner "Hermes $ACTION" "$CONFIG"

ui_step 1 "Build Rust bridge ($PROFILE)"
ui_run cargo build -p hermes-ffi "${CARGO_FLAGS[@]}"
ui_run cargo build -p uniffi-bindgen
ui_step_done

ui_step 2 "Generate Swift bindings"
rm -rf "$GEN"
mkdir -p "$GEN"
ui_run "$ROOT/target/debug/uniffi-bindgen" generate \
    --library "$ROOT/target/$PROFILE/libhermes_ffi.dylib" \
    --language swift --out-dir "$GEN"
mv "$GEN/hermes_ffiFFI.modulemap" "$GEN/module.modulemap"
# Link the static library by path: next to the dylib, -l would pick the dylib.
cp "$ROOT/target/$PROFILE/libhermes_ffi.a" "$GEN/libhermes_ffi.a"
ui_step_done

ui_step 3 "Build app ($CONFIG)"
(cd "$ROOT/app" && ui_run xcodegen generate --quiet)
ui_run xcodebuild -project "$ROOT/app/Hermes.xcodeproj" -scheme Hermes \
    -configuration "$CONFIG" -derivedDataPath "$DERIVED" \
    -destination 'platform=macOS' build
ui_step_done

ui_step 4 "Sign"
# The Keychain ties "Always Allow" to the signer's team ID. An Apple Development
# certificate keeps it across rebuilds; a self-signed or ad hoc signature
# changes with every build, so every build asks for the Keychain again.
# HERMES_SIGN_IDENTITY picks a certificate; otherwise the first Apple
# Development identity in the keychain, else the local self-signed one.
SIGN_ID="${HERMES_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development/ {print $2; exit}')}"
if [[ -n "$SIGN_ID" ]]; then
    ui_run codesign --force --sign "$SIGN_ID" --timestamp=none \
        --entitlements "$ROOT/app/Hermes/Hermes.entitlements" "$APP"
    ui_step_done "signed with a development certificate"
else
    ui_step_done "$("$ROOT/scripts/sign-local.sh" "$APP")"
fi

quit_running() {
    local pid
    for pid in $(pgrep -x Hermes || true); do
        if ! ps -o args= -p "$pid" | grep -q -- -NSTreatUnknownArgumentsAsOpen; then
            kill "$pid" 2>/dev/null || true
        fi
    done
}

case "$ACTION" in
    build) ui_done "Built" "$APP" ;;
    run)
        ui_step 5 "Launch"
        quit_running
        open "$APP"
        ui_step_done "$APP"
        ui_done "Running"
        ;;
    install)
        ui_step 5 "Install to /Applications"
        quit_running
        rm -rf /Applications/Hermes.app
        cp -R "$APP" /Applications/Hermes.app
        ui_step_done "/Applications/Hermes.app"
        ui_done "Installed"
        ;;
esac
