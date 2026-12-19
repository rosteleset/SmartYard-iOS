#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
link=Packages/BluetoothAccess/PrivateProvider
case "${1:-}" in
    --ble)
        module="${SMARTYARD_BLE_PATH:-$(pwd)/../../SmartYardBLE-iOS}"
        if [[ -z "${SMARTYARD_BLE_PATH:-}" && -L "$link" && -d "$link" ]]; then
            module="$link"
        fi
        if [[ ! -x "$module/install.sh" || ! -f "$module/Package.swift" ]]; then
            echo "Set SMARTYARD_BLE_PATH to the local SmartYardBLE-iOS checkout." >&2
            exit 1
        fi
        module="$(cd "$module" && pwd -P)"
        "$module/install.sh"
        ln -sfn "$module" "$link"
        ;;
    "")
        if [[ -L "$link" ]]; then unlink "$link"; fi
        ;;
    *) echo "Usage: ./setup.sh [--ble]" >&2; exit 1 ;;
esac
if [[ -x Packages/LinphoneSDK/install.sh ]]; then
    ./Packages/LinphoneSDK/install.sh
fi
