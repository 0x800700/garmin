#!/usr/bin/env bash
set -euo pipefail

CIQ_HOME="/root/.Garmin/ConnectIQ"
DEVICE="${GARMIN_DEVICE:-venu2}"
BUILD_MODE="${BUILD_MODE:-prg}"
PROJECT_DIR="/workspace/garmin-app"
OUT_DIR="${PROJECT_DIR}/bin"
KEY_FILE="${PROJECT_DIR}/developer_key.der"

mkdir -p "${CIQ_HOME}/Sdks" "${OUT_DIR}"

MONKEYBRAINS="$(find "${CIQ_HOME}/Sdks" -name 'monkeybrains.jar' | sort | tail -n 1 || true)"

if [ -z "${MONKEYBRAINS}" ]; then
  if [ -z "${GARMIN_USERNAME:-}" ] || [ -z "${GARMIN_PASSWORD:-}" ]; then
    echo "Connect IQ SDK is not cached in Docker volume yet." >&2
    echo "Garmin requires a developer account to download the SDK & device profiles once." >&2
    echo "Run: GARMIN_USERNAME=... GARMIN_PASSWORD=... docker compose --profile garmin run --rm garmin-builder" >&2
    exit 1
  fi
  connect-iq-sdk-manager-cli agreement accept
  connect-iq-sdk-manager-cli login
  connect-iq-sdk-manager-cli sdk download
  connect-iq-sdk-manager-cli device download --manifest "${PROJECT_DIR}/manifest.xml"
  MONKEYBRAINS="$(find "${CIQ_HOME}/Sdks" -name 'monkeybrains.jar' | sort | tail -n 1 || true)"
fi

if [ -z "${MONKEYBRAINS}" ]; then
  echo "ERROR: monkeybrains.jar not found in ${CIQ_HOME}/Sdks" >&2
  exit 1
fi

if [ ! -f "${KEY_FILE}" ]; then
  echo "Generating 4096-bit RSA developer_key.der..."
  openssl genrsa -out "${OUT_DIR}/dev_key.pem" 4096 >/dev/null 2>&1
  openssl pkcs8 -topk8 -inform PEM -outform DER -in "${OUT_DIR}/dev_key.pem" -out "${KEY_FILE}" -nocrypt
  rm -f "${OUT_DIR}/dev_key.pem"
fi

if [ "${BUILD_MODE}" = "iq" ]; then
  echo "Exporting WatchCards.iq for Connect IQ Store..."
  java -Dfile.encoding=UTF-8 -jar "${MONKEYBRAINS}" \
    -o "${OUT_DIR}/WatchCards.iq" \
    -f "${PROJECT_DIR}/monkey.jungle" \
    -y "${KEY_FILE}" \
    -e \
    -w
  echo "Built: ${OUT_DIR}/WatchCards.iq"
else
  echo "Building WatchCards.prg for device=${DEVICE}..."
  java -Dfile.encoding=UTF-8 -jar "${MONKEYBRAINS}" \
    -o "${OUT_DIR}/WatchCards-${DEVICE}.prg" \
    -f "${PROJECT_DIR}/monkey.jungle" \
    -y "${KEY_FILE}" \
    -d "${DEVICE}" \
    -w
  echo "Built: ${OUT_DIR}/WatchCards-${DEVICE}.prg"
fi
