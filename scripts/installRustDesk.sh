#!/bin/bash
# ====================================================
# DisplayStation - RustDesk unattended access setup
#
# Usage:
#   bash scripts/installRustDesk.sh               # install/upgrade, prompt for the remote connection password, print ID
#   bash scripts/installRustDesk.sh --update-only # install/upgrade only, keep existing password
#
# Uses RustDesk's public servers. Record the ID and password in Passportal.
# The password is NOT saved on this device.
# ====================================================

set -uo pipefail

MIN_PW_LENGTH=12    # shortest password accepted at the prompt
GEN_PW_LENGTH=128   # length used if the tech leaves the prompt blank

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
    echo "Existing password was kept."
    exit 0
fi

# ----------------------------------------------------
# 3. Prompt for the remote connection password
# ----------------------------------------------------
echo "[3/4] Remote connection password"
echo "Enter the password techs will use to connect to this DisplayStation."
echo "Leave it blank to generate a random ${GEN_PW_LENGTH}-character password."

GENERATED=0
while true; do
    read -r -s -p "Password: " RD_PASSWORD; echo
    if [ -z "$RD_PASSWORD" ]; then
        RD_PASSWORD="$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$GEN_PW_LENGTH")"
        GENERATED=1
        break
    fi
    if [ "${#RD_PASSWORD}" -lt "$MIN_PW_LENGTH" ]; then
        echo "Password must be at least $MIN_PW_LENGTH characters. Try again."
        continue
    fi
    read -r -s -p "Confirm password: " RD_CONFIRM; echo
    if [ "$RD_PASSWORD" = "$RD_CONFIRM" ]; then
        break
    fi
    echo "Passwords did not match. Try again."
done
unset RD_CONFIRM

# ----------------------------------------------------
# 4. Apply the password
# ----------------------------------------------------
echo "[4/4] Applying password..."

if ! sudo rustdesk --password "$RD_PASSWORD" > /dev/null; then
    echo "ERROR: Failed to set the RustDesk password."
    exit 1
fi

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
echo " RECORD THESE IN PASSPORTAL NOW"
echo "======================================"
echo " Host:        $(hostname)"
echo " RustDesk ID: ${RD_ID:-<not ready - run: sudo rustdesk --get-id>}"
if [ "$GENERATED" -eq 1 ]; then
    echo " Generated password:"
    echo "$RD_PASSWORD"
else
    echo " Password:    (the one you just entered)"
fi
echo "======================================"
echo "The password is not stored anywhere on this device."
echo "Test a connection from the office before leaving site."
unset RD_PASSWORD
