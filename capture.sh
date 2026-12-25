#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact public preview URL.}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an evidence directory outside the project.}"

case "$(realpath -m "$CAPTURE_DIR")/" in
  "$(realpath "$PROJECT_DIR")/"*)
    echo "CAPTURE_DIR must be outside the source project." >&2
    exit 1
    ;;
esac

cd "$PROJECT_DIR"
# The shared runtime handles browser lifecycle, navigation classification,
# rendered-content readiness, desktop/mobile viewports, and closing its browser.
# Strict mode makes application page errors or failed same-origin assets fatal.
set +e
CAPTURE_READY_SELECTOR="#app" CAPTURE_STRICT=1 \
  /usr/bin/time -p node "${RUNTIME_DIR:?}/scripts/default-capture.mjs"
status=$?
set -e
exit "$status"
