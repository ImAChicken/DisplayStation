#!/bin/bash
# ====================================================
# DisplayStation - RustDesk unattended access setup
#
# Usage:
#   bash scripts/installRustDesk.sh               # install/upgrade, set a NEW password, print ID + password
#   bash scripts/installRustDesk.sh --update-only # install/upgrade only, keep existing password
#
# Record the printed ID and password in Hudu. The password is NOT saved on this device.
# ====================================================

set -uo pipefail

# ----------------------------------------------------
# ATG RustDesk server settings
# Leave blank to use RustDesk's public servers (not recommended for client sites).
# Fill in EITHER the three server values OR the exported config string.
# ----------------------------------------------------
RUSTDESK_ID_SERVER=""      # e.g. rustdesk.example.com
RUSTDESK_RELAY_SERVER=""   # usually the same host as the ID server
RUSTDESK_KEY=""            # contents of id_ed25519.pub from the server's data folder
RUSTDESK_CONFIG_STRING=""  # alternative: config string exported from a configured client

PW_LENGTH=128              # unattended-access password length (letters and digits only)

# ----------------------------------------------------

if [ "$EUID" -eq 0 ]; then
    echo "Run this script as the normal user, NOT sudo."
    exit 1
fi

UPDATE_ONLY=0
[ "${1:-}" = "--update-only" ] && UPDATE_ONLY=1

ARCH="$(dpkg --print-architecture)"
case "$ARCH" in
    amd64) DEB_SUFFIX="x86_64.deb" ;;
    arm64) DEB_SUFFIX="aarch64.deb" ;;
    *) echo "Unsupported architecture: $ARCH"; exit 1 ;;
esac

echo "======================================"
echo "RustDesk setup for DisplayStation"
echo "======================================"

# ----------------------------------------------------
# 1. Download the latest stable release (pre-releases are skipped)
# ----------------------------------------------------
echo "[1/4] Finding latest RustDesk release..."

DEB_URL="$(curl -fsSL https://api.github.com/repos/rustdesk/rustdesk/releases/latest | python3 -c '
import json, sys
suffix = sys.argv[1]
for asset in json.load(sys.stdin).get("assets", []):
    name = asset["name"]
    if name.startswith("rustdesk-") and name.endswith(suffix) and "sciter" not in name:
        print(asset["browser_download_url"])
        break
' "$DEB_SUFFIX")"

if [ -z "$DEB_URL" ]; then
    echo "ERROR: Could not find a RustDesk .deb for $ARCH. Check internet access to github.com."
    exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
DEB_FILE="$TMP_DIR/$(basename "$DEB_URL")"

echo "Downloading $(basename "$DEB_URL")..."
if ! curl -fL --retry 3 -o "$DEB_FILE" "$DEB_URL"; then
    echo "ERROR: Download failed."
    exit 1
fi

# ----------------------------------------------------
# 2. Install and start the service
# ----------------------------------------------------
echo "[2/4] Installing RustDesk..."

sudo apt install -y "$DEB_FILE" || { echo "ERROR: apt install failed."; exit 1; }
sudo systemctl enable --now rustdesk
sleep 5   # give the service time to create its config

if [ "$UPDATE_ONLY" -eq 1 ]; then
    echo ""
    echo "RustDesk updated: $(rustdesk --version 2>/dev/null || echo 'version unknown')"
    echo "Existing password and server settings were kept."
    exit 0
fi

# ----------------------------------------------------
# 3. Point the client at the ATG server
# ----------------------------------------------------
echo "[3/4] Applying server settings..."

if [ -n "$RUSTDESK_CONFIG_STRING" ]; then
    sudo rustdesk --config "$RUSTDESK_CONFIG_STRING"
    echo "Applied exported config string."
elif [ -n "$RUSTDESK_ID_SERVER" ]; then
    sudo rustdesk --option custom-rendezvous-server "$RUSTDESK_ID_SERVER"
    sudo rustdesk --option relay-server "${RUSTDESK_RELAY_SERVER:-$RUSTDESK_ID_SERVER}"
    [ -n "$RUSTDESK_KEY" ] && sudo rustdesk --option key "$RUSTDESK_KEY"
    echo "Using ID server: $RUSTDESK_ID_SERVER"
else
    echo "WARNING: No ATG server configured. Using RustDesk public servers."
fi

# ----------------------------------------------------
# 4. Set a unique unattended-access password
# ----------------------------------------------------
echo "[4/4] Setting unattended-access password..."

RD_PASSWORD="$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$PW_LENGTH")"
sudo rustdesk --password "$RD_PASSWORD" > /dev/null

sudo systemctl restart rustdesk
sleep 5

RD_ID=""
for _ in 1 2 3 4 5 6; do
    RD_ID="$(sudo rustdesk --get-id 2>/dev/null | tr -d '[:space:]')"
    [ -n "$RD_ID" ] && break
    sleep 5
done

echo ""
echo "======================================"
echo " RECORD THESE IN HUDU NOW"
echo "======================================"
echo " Host:     $(hostname)"
echo " RustDesk ID: ${RD_ID:-<not ready - run: sudo rustdesk --get-id>}"
echo " Password:"
echo "$RD_PASSWORD"
echo "======================================"
echo "The password is not stored anywhere on this device."
echo "Test a connection from the office before leaving site."
