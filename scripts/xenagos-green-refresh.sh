#!/bin/bash
# Copy the live guide data into GREEN (staging). Reads live, never writes it. Everything saved on green is replaced.
#   scripts/xenagos-green-refresh.sh
set -euo pipefail
live() { kubectl -n xenagos exec deploy/praga-guides -c praga -- "$@"; }
green() { kubectl -n xenagos-green exec -i "$(kubectl -n xenagos-green get pod -l app=praga-guides -o name | head -1)" -c praga -- "$@"; }
live tar czf - -C /data guides trips inbox | green sh -c 'rm -rf /data/guides /data/trips /data/inbox && tar xzf - -C /data'
# a new pod re-bakes the copied pages with green's own build
kubectl -n xenagos-green delete pod -l app=praga-guides --wait=false
kubectl -n xenagos-green rollout status deploy/praga-guides --timeout=180s
echo "green refreshed from live $(TZ=Europe/Prague date '+%F %H:%M')"
