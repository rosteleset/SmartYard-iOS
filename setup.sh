#!/bin/bash
set -euo pipefail

cd -P "$(dirname "$0")"
link=Packages/BluetoothAccess/PrivateProvider

case "${1:-}" in
    --ble)
        if [[ -e "$link" && ! -L "$link" ]]; then
            echo "Expected a symlink at $link. Refusing to replace local files." >&2
            exit 1
        fi
        module="${SMARTYARD_BLE_PATH:-$link}"
        if [[ ! -f "$module/Package.swift" ]]; then
            echo "Set SMARTYARD_BLE_PATH to a prepared local SmartYardBLE-iOS package." >&2
            exit 1
        fi
        module="$(cd "$module" && pwd -P)"
        if [[ ! "$link" -ef "$module" ]]; then
            ln -sfn "$module" "$link"
        fi
        echo "BluetoothAccess is ready."
        ;;
    "")
        if [[ -L "$link" ]]; then unlink "$link"; fi
        ;;
    *) echo "Usage: ./setup.sh [--ble]" >&2; exit 1 ;;
esac
if [[ -x Packages/LinphoneSDK/install.sh ]]; then
    ./Packages/LinphoneSDK/install.sh
fi
