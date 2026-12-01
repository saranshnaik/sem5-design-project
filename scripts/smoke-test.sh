#!/bin/sh
# Smoke test: start the app with the model mounted, check the page, /sanitize and the non-root user.
# Needs ./model (Git LFS) and internet on first start (the similarity model downloads into a cache volume).
set -eu
export MSYS_NO_PATHCONV=1  # Git Bash on Windows would otherwise rewrite /srv/... paths

IMG="${IMG:-sanitizer:local}"
NAME="${NAME:-sanitizer-smoke}"
PORT="${PORT:-5001}"
HERE="$(pwd -W 2>/dev/null || pwd)"   # pwd -W gives a Windows path under Git Bash
MODEL_DIR="${MODEL_DIR:-$HERE/model}"
CACHE="${CACHE:-sanitizer-smoke-cache}"
cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; docker volume rm "$CACHE" >/dev/null 2>&1 || true; }
trap cleanup EXIT

[ -f "model/final_sanitizer_model/model.safetensors" ] || { echo "FAIL: model missing in ./model (run 'git lfs pull')"; exit 1; }
size="$(wc -c < model/final_sanitizer_model/model.safetensors)"
[ "$size" -gt 1000000 ] || { echo "FAIL: model.safetensors is a Git LFS pointer, run 'git lfs pull'"; exit 1; }

[ "${SKIP_BUILD:-0}" = "1" ] || docker build -t "$IMG" .
cleanup
docker run -d --name "$NAME" -p "$PORT:5000" -v "$MODEL_DIR:/srv/model:ro" -v "$CACHE:/home/app/.cache/huggingface" "$IMG" >/dev/null

i=0
until curl -sf "http://127.0.0.1:$PORT/" >/dev/null 2>&1; do
  i=$((i + 1)); [ "$i" -le 150 ] || { echo "FAIL: server did not start"; docker logs "$NAME" | tail -20; exit 1; }
  sleep 4
done

out="$(curl -s -X POST "http://127.0.0.1:$PORT/sanitize" -H 'Content-Type: application/json' \
  -d '{"query":"My name is John Smith and my phone number is 9876543210, please check my account."}')"
printf '%s' "$out" | grep -q '"sanitized"' || { echo "FAIL: /sanitize returned: $out"; exit 1; }

uid="$(docker exec "$NAME" id -u)"
[ "$uid" != "0" ] || { echo "FAIL: container runs as root"; exit 1; }

echo "PASS: smoke test (uid=$uid)"
echo "sanitize output: $out"
