#!/usr/bin/env bash
# usage: contract_test.sh IMAGE PORT HEALTH_PATH GOLDEN_JSON
set -euo pipefail
IMAGE=$1; PORT=$2; HEALTH=$3
CID=$(docker run -d -p "$PORT:$PORT" "$IMAGE")
trap 'docker rm -f "$CID" >/dev/null' EXIT
for i in $(seq 1 60); do curl -fs "localhost:$PORT$HEALTH" >/dev/null && break; sleep 2; done
curl -fs "localhost:$PORT$HEALTH" >/dev/null
echo "health OK (golden request comparison: TODO in POC week 5)"
