#!/usr/bin/env bash
# Decide which CI jobs a change needs. Prints `rust=true|false` and
# `app=true|false`, one per line, for $GITHUB_OUTPUT.
#
# Usage: scripts/ci/scope.sh [base-ref]
#   With a base ref (a pull request), only the jobs the changed files can
#   affect run; without one (a push to main, a run by hand), everything runs.
#
#   rust: the bridge, the vendored engine, the workspace manifests, toolchain
#         and Cargo config, and the CI files themselves.
#   app:  everything `rust` covers, plus the SwiftUI app and its build scripts.
#   A change to notes only (Markdown, licence files, design pictures) runs
#   neither.
set -euo pipefail

base="${1:-}"
if [[ -z "$base" ]]; then
    printf 'rust=true\napp=true\n'
    exit 0
fi

rust=false app=false
while IFS= read -r file; do
    case "$file" in
        crates/* | vendor/* | Cargo.toml | Cargo.lock | rust-toolchain.toml | .cargo/* \
            | .github/workflows/* | scripts/ci/*)
            rust=true app=true ;;
        app/* | scripts/* | justfile)
            app=true ;;
        *.md | LICENSE* | NOTICE* | design/* | .github/ISSUE_TEMPLATE/* | .github/*.md | .gitignore) ;;
        *)
            # Anything else may feed a build: run both, to be safe.
            rust=true app=true ;;
    esac
done < <(git diff --name-only "$base"...HEAD)

printf 'rust=%s\napp=%s\n' "$rust" "$app"
