#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.release-tools/bin:$PATH"
platform="${1:-android}"
endpoint="${PURCHASE_VERIFICATION_URL:-}"
if [[ "$endpoint" != https://* || "$endpoint" == *example* ]]; then
  echo 'Set PURCHASE_VERIFICATION_URL to the live HTTPS /verify endpoint before a submission build.' >&2
  exit 1
fi
if [[ "$platform" == android ]]; then
  test -f android/key.properties || { echo 'Provision upload signing with scripts/create_upload_key.py or restore your registered key.' >&2; exit 1; }
  flutter build appbundle --release --dart-define="PURCHASE_VERIFICATION_URL=$endpoint"
elif [[ "$platform" == ios ]]; then
  flutter build ipa --release --dart-define="PURCHASE_VERIFICATION_URL=$endpoint"
else
  echo 'Usage: scripts/build_release.sh android|ios' >&2; exit 1
fi
