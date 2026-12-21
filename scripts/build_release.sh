#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.release-tools/bin:$PATH"
platform="${1:-android}"
# Store builds must never include developer mode (it unlocks Premium free).
if [[ -n "${DEV_MODE:-}" ]]; then
  echo 'DEV_MODE is set in the environment. Unset it: store builds always disable developer mode.' >&2
  exit 1
fi
if [[ "$platform" == android ]]; then
  # Android purchases are checked by the verification service.
  endpoint="${PURCHASE_VERIFICATION_URL:-}"
  if [[ "$endpoint" != https://* || "$endpoint" == *example* ]]; then
    echo 'Set PURCHASE_VERIFICATION_URL to the live HTTPS /verify endpoint before an Android submission build.' >&2
    exit 1
  fi
  test -f android/key.properties || { echo 'Provision upload signing with scripts/create_upload_key.py or restore your registered key.' >&2; exit 1; }
  flutter build appbundle --release --dart-define=DEV_MODE=false --dart-define="PURCHASE_VERIFICATION_URL=$endpoint"
elif [[ "$platform" == ios ]]; then
  # iPhone purchases are checked on the device with StoreKit; no server needed.
  flutter build ipa --release --dart-define=DEV_MODE=false
else
  echo 'Usage: scripts/build_release.sh android|ios' >&2; exit 1
fi
