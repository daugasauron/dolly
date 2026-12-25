#!/usr/bin/env bash
# The demo videos the domain's agents/ page shows, which git does not hold: each file of
# sites/slopshare.dev/agents/videos.sha256 (sha256sum's format) in agents/videos/, from the assets
# of the GitHub release showcase-videos, where one is named by its SHA-256. A file already there
# with its digest is kept. Packaging never runs this: it takes the videos that are there. A new video: put it in agents/videos/, add its line, upload its asset.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
while read -r sha256 name; do
  bash scripts/fetch-verified-file.sh \
    "https://github.com/daugasauron/dolly/releases/download/showcase-videos/${sha256}.mp4" \
    "${sha256}" "sites/slopshare.dev/agents/videos/${name}" > /dev/null
done < sites/slopshare.dev/agents/videos.sha256
