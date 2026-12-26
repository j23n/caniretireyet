#!/bin/bash
# Sync between the Mac app, an iPhone simulator and an iPad simulator on this Mac, through a folder
# instead of iCloud (App/README.md, "Trying sync on one Mac"). `make try-sync` builds the app first.
#
#   try-sync.sh start     opens the three, each in a test profile of its own; again, to reopen them
#   try-sync.sh pause     takes all three offline
#   try-sync.sh resume    brings them back
#   try-sync.sh clean     closes them and deletes the trial
#
# PRODUCTS: the build's folder. LIBRARY: a library folder to copy into the trial, the made-up example
# library without it. Everything is in .build/try-sync and in each app's test profile.
set -euo pipefail
cd "$(dirname "$0")/../.."

trial="$PWD/.build/try-sync"
container="$trial/iCloud"
products="${PRODUCTS:-$PWD/.build/DerivedData/Build/Products}"
mac_app="$products/Debug/Last Monday.app"
ios_app="$products/Debug-iphonesimulator/Last Monday.app"
example="$PWD/Sources/TestSupport/Resources/ExampleLibrary"

fail() { echo "$1" >&2; exit 1; }
simulators() { cat "$trial/simulators" 2>/dev/null || true; }
bundle_id() { cat "$trial/bundle-id"; }
# Only the copy this script opened, never an installed Last Monday.
close_mac() { pkill -f "$mac_app/Contents/MacOS/" || true; }
mac_runs() { pgrep -f "$mac_app/Contents/MacOS/" > /dev/null; }

make_trial() {
  local library="${LIBRARY:-$example}"
  [ -f "$library/library.json" ] || fail "No library.json in $library."
  mkdir -p "$container"
  /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$mac_app/Contents/Info.plist" > "$trial/bundle-id"
  {
    python3 .github/scripts/screenshots.py pick-iphone
    python3 .github/scripts/screenshots.py pick-ipad
  } > "$trial/simulators"
  # A new name each time, so no trial finds an earlier one's settings.
  local name; name="sync-$(date +%Y%m%d-%H%M%S)"
  # The Mac's profile has the library before it opens (TestProfile.folder).
  local profile="$HOME/Library/Application Support/$(bundle_id)/Profiles/$name"
  mkdir -p "$profile/Library"
  cp -R "$library/." "$profile/Library/"
  echo "$name" > "$trial/name"
}

start() {
  [ -d "$mac_app" ] && [ -d "$ios_app" ] || fail "The app isn't built. Run: make try-sync"
  if [ -f "$trial/name" ]; then
    [ -z "${LIBRARY:-}" ] || fail "A trial is there already. Run make try-sync-clean first to start one with another library."
  else
    rm -rf "$trial"
    make_trial
  fi
  local name simulator
  name="$(cat "$trial/name")"

  close_mac
  open -n "$mac_app" --args -testProfile "$name" -syncFolder "$container"
  if [ -z "$(ls -A "$container/Sync/keys" 2>/dev/null)" ]; then
    echo "On the Mac: Settings, Sync, Turn On Sync, and save the recovery code. The iPhone and the iPad open once that's done."
    sleep 10
    until [ -n "$(ls -A "$container/Sync/keys" 2>/dev/null)" ]; do
      mac_runs || fail "Last Monday isn't open on the Mac. If you didn't close it, it crashed: see Console, Crash Reports. Run make try-sync to open it again."
      sleep 2
    done
  fi
  # Xcode 27 shows simulators in Device Hub, Xcode 26 in Simulator. They run without either.
  # The chosen Xcode's own, when several are installed.
  local xcode; xcode="$(xcode-select -p)"
  open "$xcode/Applications/Simulator.app" 2>/dev/null || open "$xcode/../Applications/DeviceHub.app" 2>/dev/null \
    || echo "Open the simulators' window yourself: Simulator, or Device Hub in Xcode 27."
  for simulator in $(simulators); do
    xcrun simctl bootstatus "$simulator" -b > /dev/null
    xcrun simctl install "$simulator" "$ios_app"
    xcrun simctl launch --terminate-running-process "$simulator" "$(bundle_id)" \
      -testProfile "$name" -syncFolder "$container" > /dev/null
  done
  echo "All three are open. To add the iPhone and the iPad: on the Mac, Settings, Sync, Add a Device. On the other one, Settings, Sync, Join Another Device."
}

clean() {
  [ -f "$trial/name" ] || { rm -rf "$trial"; echo "No trial to delete."; return; }
  local name bundle domain simulator data
  name="$(cat "$trial/name")"
  bundle="$(bundle_id)"
  [ -n "$name" ] && [ -n "$bundle" ] || fail "The trial's name is missing in $trial."
  close_mac
  rm -rf "$HOME/Library/Application Support/$bundle/Profiles/$name"
  defaults delete "$bundle.profile.$name" 2>/dev/null || true
  # What's left of it is an empty file.
  rm -f "$HOME/Library/Preferences/$bundle.profile.$name.plist"
  # The app remembers the profile it was in. By path too, because the ID alone can mean a sandboxed app's settings.
  for domain in "$bundle" "$HOME/Library/Preferences/$bundle"; do
    [ "$(defaults read "$domain" testProfiles.active 2>/dev/null)" != "$name" ] || defaults delete "$domain" testProfiles.active
  done
  for simulator in $(simulators); do
    xcrun simctl bootstatus "$simulator" -b > /dev/null
    xcrun simctl terminate "$simulator" "$bundle" 2>/dev/null || true
    data="$(xcrun simctl get_app_container "$simulator" "$bundle" data 2>/dev/null)" || continue
    rm -rf "$data/Library/Application Support/$bundle/Profiles/$name"
    rm -f "$data/Library/Preferences/$bundle.profile.$name.plist"
  done
  rm -rf "$trial"
  echo "The trial is deleted."
}

case "${1:-}" in
  start) start ;;
  pause) [ -d "$container" ] || fail "No trial is there. Run: make try-sync"
    touch "$container/paused"; echo "All three are offline. make try-sync-resume brings them back." ;;
  resume) rm -f "$container/paused"; echo "All three are online again. Choose Sync Now, or wait a minute." ;;
  clean) clean ;;
  *) fail "Usage: try-sync.sh start | pause | resume | clean" ;;
esac
