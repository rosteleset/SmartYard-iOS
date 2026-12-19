#!/bin/bash
set -euo pipefail

# Modify only the processed app plist, including when switching builds in place.
plist="$TARGET_BUILD_DIR/$INFOPLIST_PATH"
for mode in bluetooth-central bluetooth-peripheral location; do
    existing="$(plutil -extract UIBackgroundModes json -o - "$plist" | tr -d '[]" ' | tr ',' '\n')"
    if [[ -f "$SRCROOT/Packages/BluetoothAccess/PrivateProvider/Package.swift" ]]; then
        if ! grep -Fxq "$mode" <<< "$existing"; then
            /usr/libexec/PlistBuddy -c "Add :UIBackgroundModes: string $mode" "$plist"
        fi
    else
        index="$(awk -v mode="$mode" '$0 == mode { print NR - 1; exit }' <<< "$existing")"
        if [[ -n "$index" ]]; then
            plutil -remove "UIBackgroundModes.$index" "$plist"
        fi
    fi
done
