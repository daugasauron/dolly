#!/usr/bin/env bash
# serve-share.sh FOLDER [PAGE_ORIGIN]: the company's shared folder, read only, over WebDAV on
# 127.0.0.1:9112/nordwind, for the analyst's sandbox on PAGE_ORIGIN (http://127.0.0.1:8080):
# upstream rclone 1.76.1 or later (rclone.org/downloads), as demos/rclone/README.md serves it.
# The sandbox copies it into ~/data when it starts.
set -euo pipefail
folder="$1"
origin="${2:-http://127.0.0.1:8080}"
exec "${RCLONE:-rclone}" serve webdav "$folder" --read-only --addr 127.0.0.1:9112 --baseurl nordwind \
  --dir-cache-time 0s \
  --response-header "Access-Control-Allow-Origin: $origin" \
  --response-header 'Access-Control-Allow-Methods: GET, HEAD, PROPFIND' \
  --response-header 'Access-Control-Allow-Headers: Content-Type, Depth'
