#!/usr/bin/env bash
set -euo pipefail
services=(admin frontier lobby login patch web world)
children=()
for service in "${services[@]}"; do
    "/opt/kawari/current/bin/kawari-$service" &
    children+=("$!")
done
trap 'kill "${children[@]}" 2>/dev/null || true' EXIT
trap 'exit 0' TERM INT
wait -n
exit 1
