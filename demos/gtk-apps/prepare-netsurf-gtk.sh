#!/usr/bin/env bash
# Prints the directory of NetSurf's GTK front end, from the release the Wine
# demo pins and prepares (demos/wine/prepare-netsurf.sh: the browser's core and
# its libraries, patched, with their generated sources), with the links into
# the release's resources followed and the messages of its six languages
# split by the release's perl tool, as its makefile has them.
set -euo pipefail
export PERL_HASH_SEED=0 PERL_PERTURB_KEYS=0
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source "${project_dir}/config/source-pins.sh"
# Called as demos/wine/prepare-sources.sh calls it: the tree's name hashes the script's path.
core="$(cd "${project_dir}" && bash demos/wine/prepare-netsurf.sh)"
archive="$("${project_dir}/scripts/fetch-verified-file.sh" "${DOLLY_NETSURF_URL}" "${DOLLY_NETSURF_SHA256}" \
  "${project_dir}/.cache/netsurf-all-${DOLLY_NETSURF_VERSION}.tar.gz")"
recipe_hash="$({ basename -- "${core}"; sha256sum "${BASH_SOURCE[0]}"; } | sha256sum | cut -c1-16)"
output="${project_dir}/build/generated/netsurf-gtk-${DOLLY_NETSURF_VERSION}-${recipe_hash}"
if [[ ! -d "${output}" ]]; then
  temporary="$(mktemp -d "${project_dir}/build/generated/.netsurf-gtk.XXXXXX")"
  trap 'rm -rf -- "${temporary}"' EXIT
  release="netsurf-all-${DOLLY_NETSURF_VERSION}/netsurf"
  tar -xzf "${archive}" --strip-components=1 -C "${temporary}" "${release}/frontends/gtk" "${release}/resources"
  # res/Messages links to the English messages, which are made below.
  rm "${temporary}/netsurf/frontends/gtk/res/Messages"
  cp -aL "${temporary}/netsurf/frontends/gtk" "${temporary}/gtk"
  for language in de en fr it nl zh_CN; do
    mkdir -p "${temporary}/gtk/res/${language}"
    # From the release's directory: the tool writes the name it was given into the messages.
    (cd "${core}/netsurf" && perl tools/split-messages.pl -l "${language}" -p gtk -f messages -z \
      -o "${temporary}/Messages.gz" resources/FatMessages)
    # Compressed again without the time of the run, which its gzip header carries.
    gzip -dc "${temporary}/Messages.gz" | gzip -9n > "${temporary}/gtk/res/${language}/Messages"
    rm "${temporary}/Messages.gz"
  done
  cp "${temporary}/gtk/res/en/Messages" "${temporary}/gtk/res/Messages"
  mv -T -- "${temporary}/gtk" "${output}"
fi
printf '%s\n' "${output}"
