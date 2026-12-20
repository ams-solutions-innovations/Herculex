#!/bin/sh
# Compiles ios/WatchShared/WatchProtocol.swift with the self-test and runs it on macOS.
# WatchOutbox and WatchDiskStore have no WatchConnectivity dependency, so no simulator is needed.
set -e
cd "$(dirname "$0")/.."
out="$(mktemp -d)/watch_outbox_selftest"
xcrun swiftc -O ios/WatchShared/WatchProtocol.swift tool/watch_outbox_selftest/main.swift -o "$out"
"$out"
