#!/usr/bin/env bash
# What a branch's changes rebuild, before it merges (AGENTS.md, "Changing the core"):
#   scripts/core-impact.sh [BASE [HEAD]]     BASE defaults to main, HEAD to HEAD
# Each changed path is one of:
#   two rounds   the seed compiler's sources: every image, then every image again for the
#                compiler's fixed point (libc, the compiler and its driver, the bootstrap)
#   every image  the seed's other sources and what Dollyfile-system-build compiles, which 302 of 340
#                images descend from (Slop, the engine, its commands, the module headers the seed
#                copies, the process-side contracts)
#   its images   anything else a recipe reads: the images that read it (npm run image -- --plan)
#   none         page-side code, host module JS, the kernel, docs, tasks: no image
# It reads paths, not builds: --plan in a tree with the round's images gives the count.
set -euo pipefail
base="${1:-main}" head="${2:-HEAD}"
fork="$(git merge-base "${base}" "${head}")"
twice='^(libc/|toolchain/|programs/(compiler\.cpp|compiler-main\.c|bootstrap\.c)$|programs/commands/(cc|cxx)\.c$)'
every='^(include/|abi/|host/[^/]+/[^/]+\.h$|host/(dso|stack|threads|process[^/]*)/[^/]+\.wat$|kernel/fs-record\.h$|programs/(dollyfile\.c|slop\.c|sha256\.h)$|Dollyfile-system(-build|-tools)?$|Dollyfile-core$|scripts/(build\.sh|prepare-kernel-seed\.sh|pack-seed\.mjs|build-seed-runtime\.mjs|write-build-id\.mjs|host-modules\.mjs)$)'
none='^(page/|site/|host/|kernel/|docs/|tasks/|test/|work/|demos/[^/]+/test/|.*\.md$)'
worst=none
while read -r path; do
  if [[ "${path}" =~ ${twice} ]]; then impact="two rounds"
  elif [[ "${path}" =~ ${every} ]] ||
    { [[ "${path}" == programs/commands/* ]] && grep -q "^SOURCE /dist/static/default/commands/${path##*/} " Dollyfile-system-build; }
  then impact="every image"
  elif [[ "${path}" =~ ${none} ]] && ! git grep -q -e "^SOURCE /${path} " "${head}" -- 'Dollyfile*' '*/Dollyfile*'; then impact="none"
  else impact="its images"
  fi
  printf '%-12s %s\n' "${impact}" "${path}"
  case "${impact}/${worst}" in
    "two rounds/"*) worst="two rounds" ;;
    "every image/none"|"every image/its images") worst="every image" ;;
    "its images/none") worst="its images" ;;
  esac
done < <(git diff --name-only "${fork}" "${head}")
echo "Rebuilds: ${worst}"
