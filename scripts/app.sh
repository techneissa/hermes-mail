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
# The engine's build script watches a repo-root `.env` (OAuth client IDs for
# packaged builds). Cargo treats a missing watched file as changed, so without
# one every build recompiles the engine; an empty file keeps rebuilds no-ops.
[[ -e "$ROOT/.env" ]] || : > "$ROOT/.env"
ui_run cargo build -p hermes-ffi ${CARGO_FLAGS[@]+"${CARGO_FLAGS[@]}"}
ui_run cargo build -p uniffi-bindgen
ui_step_done

ui_step 2 "Generate Swift bindings"
# Generate into a scratch folder and copy only what changed, so an unchanged
# bridge leaves the bindings' timestamps alone and Xcode recompiles nothing.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ui_run "$ROOT/target/debug/uniffi-bindgen" generate \
    --library "$ROOT/target/$PROFILE/libhermes_ffi.a" \
    --language swift --out-dir "$STAGE"
mv "$STAGE/hermes_ffiFFI.modulemap" "$STAGE/module.modulemap"
cp "$ROOT/target/$PROFILE/libhermes_ffi.a" "$STAGE/libhermes_ffi.a"
mkdir -p "$GEN"
changed=0
for file in "$STAGE"/*; do
    name="$(basename "$file")"
    if ! cmp -s "$file" "$GEN/$name"; then
        cp "$file" "$GEN/$name"
        changed=$((changed + 1))
    fi
done
ui_step_done "$changed file(s) changed"

ui_step 3 "Build app ($CONFIG)"
# --use-cache skips regeneration while project.yml and the file list are unchanged,
# so Xcode keeps its build state.
(cd "$ROOT/app" && ui_run xcodegen generate --quiet --use-cache)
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
# HERMES_SIGN=none (CI) leaves the build unsigned: it is checked, never run.
SIGN_ID="${HERMES_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development/ {print $2; exit}')}"
if [[ "${HERMES_SIGN:-}" == none ]]; then
    ui_step_done "skipped (HERMES_SIGN=none)"
elif [[ -n "$SIGN_ID" ]]; then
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
