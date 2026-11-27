#!/usr/bin/env bash
# freeze.sh N: a copy of this tree as it is now, of hard links (nothing builds in it), served
# on 9060 for the trader: an image build here replaces files and leaves the copy's as they were.
set -euo pipefail
tree=/home/daug/dev/dolly/work/dh-ui
frozen="${tree}/build/dh-ui-evidence/frozen-$1"
mkdir "${frozen}"
cd "${tree}"
for entry in *; do
  case "${entry}" in build|tasks|work) ;; *) cp -al "${entry}" "${frozen}/" ;; esac
done
# An image build writes the registry and other small files of dist/ in place (measured: dist/dolly-images.json,
# which made a served copy refuse its own snapshot): those are copies here, the large ones stay links.
find dist -maxdepth 1 -type f -size -8M -print0 | while IFS= read -r -d '' file; do cp --remove-destination "${file}" "${frozen}/${file}"; done
systemctl --user stop dolly-dh-ui-serve 2>/dev/null || true
systemctl --user reset-failed dolly-dh-ui-serve 2>/dev/null || true
systemd-run --user --unit dolly-dh-ui-serve -q --setenv=PATH="${PATH}" --setenv=HOME="${HOME}" --setenv=DOLLY_PORT=9060 \
  --working-directory="${frozen}" node scripts/serve-checkout.mjs deep-hedger
