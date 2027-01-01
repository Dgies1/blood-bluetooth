#!/bin/sh
# Private-bus integration tests: no system bus, BlueZ, or UDisks instance is used.
set -eu
cd -- "$(dirname -- "$0")/.."
exec dbus-run-session -- sh -eu -c '
    export DBUS_TEST_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
    export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
    exec blood test pkg/dbus/private_bus_tests.blood "$@"
' sh "$@"
