#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-run}"
case "$mode" in
    run|--verify|--debug|--logs|--telemetry) ;;
    *) echo "usage: $0 [run|--verify|--debug|--logs|--telemetry]" >&2; exit 2 ;;
esac

# Ask the calendar to quit normally. Do not terminate unrelated apps with similar names.
swift -e '
import AppKit
let existing = NSRunningApplication.runningApplications(withBundleIdentifier: "com.ardenbuilder.kairos")
for app in existing { _ = app.terminate() }
for _ in 0..<50 {
    if existing.allSatisfy({ $0.isTerminated }) { exit(0) }
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
}
print("知时仍在运行，已停止重新启动。")
exit(1)'

xcodebuild -quiet -project Kairos.xcodeproj -scheme Kairos -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath build build
app="$PWD/build/Build/Products/Debug/Kairos.app"
if [[ "$mode" == --debug ]]; then
    exec lldb -- "$app/Contents/MacOS/Kairos"
fi
/usr/bin/open -n "$app"
case "$mode" in
    --verify) sleep 2; pgrep -f "^$app/Contents/MacOS/Kairos" ;;
    --logs) /usr/bin/log stream --info --style compact --predicate 'process == "Kairos"' ;;
    --telemetry) /usr/bin/log stream --info --style compact --predicate 'subsystem == "com.ardenbuilder.kairos"' ;;
esac
