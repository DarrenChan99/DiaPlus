#!/bin/bash
# One-time setup for signed DiaPlus updates.
#  - Generates an ed25519 key pair.
#  - Writes the public key to companion/update-public-key.txt (commit this; it's built into DiaPlus).
#  - Keeps the private key outside the repo, and prints how to store it as a GitHub secret
#    so the release workflow can sign DiaPlus.zip.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEY_DIR="$HOME/.config/diaplus"
PRIVATE="$KEY_DIR/update-private-key"
PUBLIC="$ROOT/companion/update-public-key.txt"

mkdir -p "$KEY_DIR"
chmod 700 "$KEY_DIR"
PUB="$(swift "$ROOT/tools/update-key.swift" generate "$PRIVATE")"   # fails before touching $PUBLIC
printf '%s\n' "$PUB" > "$PUBLIC"

echo "Public key:  $PUBLIC (commit it)"
echo "Private key: $PRIVATE (keep it secret; back it up somewhere safe)"
echo
echo "Store the private key for GitHub Actions:"
echo "  gh secret set DIAPLUS_UPDATE_PRIVATE_KEY --repo DarrenChan99/DiaPlus < \"$PRIVATE\""
