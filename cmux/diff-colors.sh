#!/bin/sh
# diff-colors.sh <surface>: apply diff-colors.js to an open cmux diff viewer.
# Retries while the page loads, and because cmux 0.65.2 drops some socket
# requests. Never fails its caller: the diff is still usable in cmux's colours.

[ -n "${1:-}" ] || exit 0
js=$(cat "$(dirname "$0")/diff-colors.js") || exit 0

n=0
while [ "$n" -lt 20 ]; do
  out=$(cmux browser "$1" eval --script "$js" 2>&1) && [ "$out" = ok ] && exit 0
  n=$((n + 1))
  sleep 0.2
done
echo "diff-colors: $out" >&2
exit 0
