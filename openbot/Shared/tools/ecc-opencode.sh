#!/bin/bash
# ECC via opencode + freellmapi. Usage:
#   ecc-opencode.sh "<message>"            # run with default build agent
#   ecc-opencode.sh /code-review "<msg>"   # run an ECC slash-command
#   ecc-opencode.sh --agent build "<msg>"  # explicit primary agent
set -e
OPENCODE_BIN="$(command -v opencode || echo /opt/homebrew/bin/opencode)"
DIR="${1:-}"
case "$DIR" in
  --agent) AGENT="$2"; shift 2; exec "$OPENCODE_BIN" run --agent "$AGENT" "$*" ;;
  /*)      exec "$OPENCODE_BIN" run "$*" ;;
  "")      echo "usage: $0 [/ecc-command | --agent NAME] <message>"; exit 1 ;;
  *)       exec "$OPENCODE_BIN" run "$*" ;;
esac
