#!/usr/bin/env bash
# Start (or restart) a local Dovecot test server in Docker and fill it with
# sample mail, plus upstream's SMTP sink (Dovecot's submission service has no
# relay). IMAP 127.0.0.1:10993, SMTP 127.0.0.1:10588, user testuser / pass,
# self-signed certificates. Sent mail lands in /tmp/hermes-smtp-sink.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
docker rm -f hermes-dovecot >/dev/null 2>&1 || true
docker run -d --name hermes-dovecot -e USER_PASSWORD='{plain}pass' \
    -p 127.0.0.1:10993:31993 dovecot/dovecot:latest >/dev/null
for _ in $(seq 1 30); do
    nc -z 127.0.0.1 10993 2>/dev/null && break
    sleep 1
done
sleep 1
python3 -I "$ROOT/scripts/dev/seed-mail.py"

pkill -f tests/support/smtp_sink.py 2>/dev/null || true
mkdir -p /tmp/hermes-smtp-sink
TLS="$ROOT/vendor/flectar-mail-core/tests/fixtures/tls"
nohup python3 -I "$ROOT/vendor/flectar-mail-core/tests/support/smtp_sink.py" \
    /tmp/hermes-smtp-sink "$TLS/server.pem" "$TLS/server-key.pem" >/tmp/hermes-smtp-sink.log 2>&1 &
echo "SMTP sink on 127.0.0.1:10588 (pid $!)"
