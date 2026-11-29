# Hermes Mail. `just` lists the recipes.

default:
    @just --list

# Build the debug app and launch it
run:
    scripts/app.sh run debug

# Build the app without launching it (debug or release)
build profile="debug":
    scripts/app.sh build {{profile}}

# Build the release app and copy it to /Applications
install:
    scripts/app.sh install

# The bridge's tests
test:
    @[ -e .env ] || : > .env  # see scripts/app.sh: keeps engine rebuilds no-ops
    scripts/ui-run.sh cargo test -p hermes-ffi

# Remove build output (keeps .signing/)
clean:
    cargo clean
    rm -rf app/build app/Generated app/Hermes.xcodeproj

# Start a local Dovecot in Docker and fill it with sample mail
dev-mail:
    scripts/dev/mail-server.sh

# Run the debug app on a throwaway profile against `just dev-mail`
run-test profile="/tmp/hermes-test-profile":
    scripts/app.sh build debug
    -pkill -x Hermes
    open -n --env HERMES_PROFILE_DIR={{profile}} \
        --env "HERMES_DEV_ACCOUNT=testuser@hermes.test|pass|127.0.0.1|10993|127.0.0.1|10588" \
        --env FLECTAR_MAIL_TLS_INSECURE=1 app/build/Build/Products/Debug/Hermes.app
