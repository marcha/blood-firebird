#!/bin/sh
# Starts isolated servers, tests them, then removes only this run's containers and volumes.
set -eu
cd "$(dirname "$0")/.."
project="blood-firebird-test-$$"
artifacts=$(mktemp -d "${TMPDIR:-/tmp}/blood-firebird-matrix.XXXXXX")
FIREBIRD_TEST_PASSWORD=$(openssl rand -hex 24)
export FIREBIRD_TEST_PASSWORD
compose() { docker compose -p "$project" -f tests/compose.yaml "$@"; }
cleanup() { compose down --volumes --remove-orphans >/dev/null 2>&1 || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
blood check
blood test
blood build live_check.main -o "$artifacts/live-check"
compose up -d --wait --wait-timeout 180
for major in 3 4 5; do
    endpoint=$(compose port "fb$major" 3050)
    FIREBIRD_HOST=127.0.0.1
    FIREBIRD_PORT=${endpoint##*:}
    FIREBIRD_DATABASE=/var/lib/firebird/data/driver.fdb
    FIREBIRD_USER=SYSDBA
    FIREBIRD_PASSWORD=$FIREBIRD_TEST_PASSWORD
    FIREBIRD_AUTH=Srp256
    if [ "$major" = 3 ]; then FIREBIRD_AUTH=Srp; fi
    export FIREBIRD_HOST FIREBIRD_PORT FIREBIRD_DATABASE FIREBIRD_USER FIREBIRD_PASSWORD FIREBIRD_AUTH
    if ! "$artifacts/live-check" blobs writes >"$artifacts/firebird-$major.log" 2>&1; then
        cat "$artifacts/firebird-$major.log"
        echo "Integration failure; logs: $artifacts" >&2
        exit 1
    fi
    tail -1 "$artifacts/firebird-$major.log"
    if FIREBIRD_PASSWORD=deliberately-incorrect "$artifacts/live-check" >"$artifacts/rejected-$major.log" 2>&1; then
        echo "Firebird $major accepted an incorrect password" >&2
        exit 1
    fi
    # Distinguish an expected authentication error from an unrelated failure.
    if ! grep -q '335544472' "$artifacts/rejected-$major.log"; then
        cat "$artifacts/rejected-$major.log"
        exit 1
    fi
    echo "Firebird $major: encrypted login and incorrect-password rejection verified"
done
echo "Integration logs: $artifacts"
