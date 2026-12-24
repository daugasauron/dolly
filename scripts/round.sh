#!/usr/bin/env bash
# The round of docs/development.md's release step 1, on this checkout:
#   scripts/round.sh [STAGE...]   these stages (all by default), in the order below
#   scripts/round.sh verdict      whether the whole round passed on HEAD
# The stages, in order:
#   seed      the runtime, the recipes' pins
#   kernel    this checkout's kernel, built and pinned until it builds itself
#   compiler  the compilers too (C's by llvm-cc, Rust's by rust-build and cargo, Go's by go): a
#             fixed point, which a release needs
#   images    the catalog, once: the seeds it stands on hold already
#   lint      the Dollyfiles
#   suites    source, artifacts, the browser suite in Chrome and Firefox, every demo
#   gpu       the tests that need a hardware adapter in a window, on the X displays
#             DOLLY_GPU_DISPLAY names (:148,:149: one test at a time on each), each under
#             flock(1) on its display's file of DOLLY_GPU_LOCK (as many, with commas) when it is set
# A stage that changes pins commits them. Each prints its time and status here, its output going
# to build/round/STAGE.log; one that passes notes the commits it started and ended on in
# build/round/STAGE.passed. The round has passed on HEAD when every stage passed, each starting
# on the commit the one before it ended on, the last ending on HEAD, with the tree clean.
# DOLLY_BUILD_IMAGES=IMAGE,... makes it a round over those images and what they need
# (config/round-images.txt), with the tests of the core and of the demos built whole; the
# verdict is a whole catalog's only.
# The machine's own settings (the unit, its memory cap, DOLLY_IMAGE_JOBS, the display) are the caller's.
set -uo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${project_dir}"
stages=(seed kernel compiler images lint suites gpu)
selection="${DOLLY_BUILD_IMAGES:-all}"
out=build/round
mkdir -p "${out}"
# No test opens a window on the desktop of whoever runs this.
unset DISPLAY

verdict() {
  local previous="" start end built
  for stage in "${stages[@]}"; do
    read -r start end built 2>/dev/null < "${out}/${stage}.passed" || { echo "dolly: the round's ${stage} has not passed"; return 1; }
    [[ "${built}" == all ]] || { echo "dolly: the round's ${stage} covered ${built:-no named images}, not the catalog"; return 1; }
    [[ -z "${previous}" || "${start}" == "${previous}" ]] || { echo "dolly: the round's ${stage} ran on ${start:0:9}, not on ${previous:0:9}"; return 1; }
    previous="${end}"
  done
  [[ "${previous}" == "$(git rev-parse HEAD)" ]] || { echo "dolly: the round passed on ${previous:0:9}, not on HEAD"; return 1; }
  [[ -z "$(git status --porcelain)" ]] || { echo "dolly: the tree has changes the round did not test"; return 1; }
  echo "dolly: the round passed on ${previous}"
}
if [[ "${1:-}" == verdict ]]; then verdict; exit; fi

(($#)) || set -- "${stages[@]}"
for stage in "$@"; do
  [[ " ${stages[*]} " == *" ${stage} "* ]] || { echo "usage: round.sh [STAGE...] | verdict; stages: ${stages[*]}" >&2; exit 64; }
done
[[ -z "$(git status --porcelain)" ]] || { echo "dolly: the round needs a clean tree" >&2; exit 1; }

log() { echo "== $* $(date +%H:%M)"; }
# Commits what the pins changed, in the recipes and the source-pins.sh files, naming the stage
# and how long it had run, so that a round's times are in git.
commit_pins() {
  [[ -n "$(git status --porcelain)" ]] || return 0
  git add -u -- ':(glob)**/Dollyfile*' ':(glob)**/source-pins.sh'
  [[ -z "$(git status --porcelain | grep -v '^M  ')" ]] || { echo "dolly: the stage changed more than pins:"; git status --porcelain; return 1; }
  git commit -q -m "$1" -m "Round stage ${stage}: $(((SECONDS - began) / 60)) min" && log "committed $(git rev-parse --short HEAD): $1"
}
seeds() { grep -h -E '^DOLLY_(SEED_COMPILER|SEED_KERNEL|RUST_SEED|GO_SEED)_SHA256=' config/source-pins.sh demos/*/source-pins.sh; }
# The stages' steps: each runs to its end and fails on any step that failed.
stage_seed() {
  npm run build:runtime && bash scripts/prepare-image-sources.sh && node scripts/update-recipe-pins.mjs --sources &&
    node scripts/update-recipe-pins.mjs && commit_pins "Recipes: pinned for the round"
}
# Builds IMAGES and makes what they hold the seeds with the PINNERS, on the runtime of those seeds
# again until they come out the same: before the catalog, which a new seed makes stale whole.
hold_seeds() {
  local images="$1" before pinner
  shift
  for pass in 1 2 3; do
    before="$(seeds)"
    DOLLY_BUILD_IMAGES="${images}" npm run image || return 1
    for pinner in "$@"; do node "${pinner}" || return 1; done
    if [[ "$(seeds)" == "${before}" ]]; then
      # The same seeds: their URLs may name a new version.
      commit_pins "Seeds: a fixed point"
      return
    fi
    diff <(echo "${before}") <(seeds)
    commit_pins "Seeds: pinned as the round built them" && npm run build:runtime || return 1
  done
  echo "dolly: the seeds changed on each of three passes"
  return 1
}
stage_kernel() { hold_seeds kernel scripts/pin-seed-kernel.mjs; }
stage_compiler() {
  hold_seeds kernel,llvm-cc,rust-build,cargo,go scripts/pin-seed-kernel.mjs demos/llvm/pin-seed-compiler.mjs \
    demos/rust/pin-seed.mjs demos/go/pin-seed.mjs
}
stage_images() {
  for pass in 1 2 3; do
    npm run image && node scripts/update-recipe-pins.mjs || return 1
    [[ -n "$(git status --porcelain)" ]] || return 0
    commit_pins "Recipes: pinned as the round built them" || return 1
  done
  echo "dolly: the pins changed on each of three passes"
  return 1
}
# The demos whose recipes the round's images hold, all of each.
built_demos() {
  comm -23 <(node scripts/list-images.mjs | cut -f2 | grep '^demos/' | cut -d/ -f2 | sort -u) \
    <(comm -13 <(node scripts/list-images.mjs | cut -f2 | sort) <(git ls-files 'demos/**/Dollyfile*' | sort) | cut -d/ -f2 | sort -u)
}
demo_tests() {
  local demos=()
  if [[ "${selection}" != all ]]; then
    mapfile -t demos < <(for demo in $(built_demos); do ! compgen -G "demos/${demo}/test/*-browser.mjs" > /dev/null || echo "${demo}"; done)
    echo "dolly: of the demos only these were built whole and have tests: ${demos[*]:-none}"
  fi
  [[ "${selection}" != all && ${#demos[@]} == 0 ]] || node demos/run-browser-tests.mjs "$@" "${demos[@]}"
}
stage_lint() { npm run -s lint:dollyfiles; }
stage_suites() {
  local failed=0
  npm run -s test:source || failed=1
  if [[ "${selection}" == all ]]; then npm run -s test:artifacts || failed=1
  else node --test $(ls test/*.artifacts.mjs $(built_demos | sed 's|.*|demos/&/test/*.artifacts.mjs|') 2>/dev/null) || failed=1; fi
  node test/browser-tests.mjs chromium firefox || failed=1
  demo_tests || failed=1
  return "${failed}"
}
stage_gpu() {
  [[ -n "${DOLLY_GPU_DISPLAY:-}" ]] || { echo "dolly: DOLLY_GPU_DISPLAY names no X display with a hardware adapter"; return 1; }
  local options=(--display="${DOLLY_GPU_DISPLAY}") failed=0
  [[ -z "${DOLLY_GPU_LOCK:-}" ]] || options+=(--lock="${DOLLY_GPU_LOCK}")
  node test/browser-tests.mjs "${options[@]}" || failed=1
  demo_tests "${options[@]}" || failed=1
  return "${failed}"
}

log "round over ${selection} on $(git rev-parse --short HEAD): $*"
failed=""
for stage in "${stages[@]}"; do
  [[ " $* " == *" ${stage} "* ]] || continue
  start="$(git rev-parse HEAD)" began="${SECONDS}"
  rm -f -- "${out}/${stage}.passed"
  if "stage_${stage}" > "${out}/${stage}.log" 2>&1; then
    echo "${start} $(git rev-parse HEAD) ${selection}" > "${out}/${stage}.passed"
    log "${stage} passed in $(((SECONDS - began) / 60)) min"
  else
    log "${stage} FAILED in $(((SECONDS - began) / 60)) min: ${out}/${stage}.log"
    failed="${failed} ${stage}"
    # The stages after a failed build or check would test what it did not make.
    [[ "${stage}" == suites ]] || break
  fi
done
[[ -z "${failed}" ]] || { log "round failed:${failed}"; exit 1; }
[[ "$*" != "${stages[*]}" || "${selection}" != all ]] || verdict
