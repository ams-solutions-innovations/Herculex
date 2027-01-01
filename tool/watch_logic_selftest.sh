#!/bin/sh
# Compiles the watch rules (no SwiftUI, no HealthKit) with the self-test and runs it on macOS.
set -e
cd "$(dirname "$0")/.."
out="$(mktemp -d)/watch_logic_selftest"
xcrun swiftc -O ios/WatchShared/WatchProtocol.swift ios/WatchShared/WorkoutLogic.swift \
  ios/WatchShared/HeartSummary.swift ios/WatchShared/SetLogic.swift ios/WatchShared/StackLogic.swift ios/WatchShared/FinishLogic.swift \
  ios/WatchShared/FollowLogic.swift ios/WatchShared/SupersetLogic.swift ios/WatchShared/HomeLogic.swift ios/WatchShared/BodyLogic.swift ios/WatchShared/ArtLogic.swift \
  ios/WatchShared/FoodLogic.swift ios/WatchShared/FaceLogic.swift ios/WatchShared/LayoutLogic.swift \
  tool/watch_logic_selftest/main.swift tool/watch_logic_selftest/home.swift tool/watch_logic_selftest/food.swift tool/watch_logic_selftest/layout.swift tool/watch_logic_selftest/arrange.swift tool/watch_logic_selftest/superset.swift -o "$out"
"$out"
