#!/usr/bin/env bash
# The release checklist of docs/development.md, as far as a script can check it, for the site
# packaged from HEAD:
#   scripts/release-checklist.sh RELEASES [ARCHIVE]              the version's deployment
#   scripts/release-checklist.sh --showcase RELEASES [ARCHIVE]   a later one, which adds videos to it
# It verifies, assembles the deployment and boots it. It never tags, pushes, publishes, uploads
# or deploys: it ends by printing the commands that do, for the owner to run.
# A release candidate is the release before its step 4, on this machine alone:
#   1. bash scripts/round.sh, until bash scripts/round.sh verdict passes on the commit, which
#      dates the version in CHANGELOG.md
#   2. DOLLY_BUILD_IMAGES="$(paste -sd, config/domain-pages-images.txt)" bash scripts/package-pages.sh RELEASES slopshare.dev
#   3. bash scripts/release-checklist.sh RELEASES ARCHIVE
#   4. the candidate's two commands it prints: its site served as it will be deployed, and its
#      npm packages from a registry of their own.
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
showcase=""
[[ "${1:-}" != --showcase ]] || { showcase=1; shift; }
[[ $# -ge 1 ]] || { echo "usage: release-checklist.sh [--showcase] RELEASES [ARCHIVE]" >&2; exit 64; }
releases="$(realpath -- "$1")"
domain="${releases}/current"
archive="$(realpath -- "${2:-${project_dir}/published}")"
cd "${project_dir}"
# The npm packages are of the whole catalog, whichever images were packaged last.
unset DOLLY_BUILD_IMAGES
version="v$(sed -n 's/^export const DOLLY_VERSION = "\(.*\)";$/\1/p' page/version.mjs)"
commit="$(git rev-parse HEAD)"
site=https://slopshare.dev
stop() { echo "dolly: release stopped: $*" >&2; exit 1; }
began="${SECONDS}"
step() { echo "== $* ($(((SECONDS - began) / 60)) min)"; }

step "1 the tree is clean; ${version} is tagged nowhere else"
[[ -z "$(git status --porcelain)" ]] || stop "the tree has uncommitted changes"
tagged="$(git rev-parse -q --verify "refs/tags/${version}^{commit}" || true)"
[[ -d "${archive}" ]] || stop "no archive of published versions at ${archive} (before the first release: an empty directory)"
if [[ -n "${showcase}" ]]; then
  [[ -n "${tagged}" ]] && git merge-base --is-ancestor "${tagged}" HEAD || stop "HEAD does not follow the tag ${version}"
  outside="$(git diff --name-only "${tagged}" HEAD | grep -v -e '^sites/slopshare\.dev/agents/' -e '^tasks/' || true)"
  [[ -z "${outside}" ]] || stop "commits since ${version} change more than its showcase: ${outside//$'\n'/ }"
  [[ -d "${archive}/${version}" ]] || stop "${archive} holds no ${version}"
else
  [[ -z "${tagged}" || "${tagged}" == "${commit}" ]] || stop "tag ${version} names ${tagged}, not HEAD"
  [[ ! -e "${archive}/${version}" ]] || stop "${version} is already published; a fix is a new version"
  grep -q -E "^## ${version#v} \([0-9]{4}-[0-9]{2}-[0-9]{2}\)$" CHANGELOG.md ||
    stop "CHANGELOG.md does not date ${version}: its heading is ## ${version#v} (YYYY-MM-DD), the day it is released"
  bash scripts/round.sh verdict || stop "no round passed on HEAD: scripts/round.sh"
  source config/source-pins.sh && source demos/rust/source-pins.sh && source demos/go/source-pins.sh
  # The seeds this release was built with, which its GitHub release carries (docs/sources.md):
  # each pinned to this release's asset, its pinned bytes in .cache.
  seeds=() digests=""
  for seed in DOLLY_SEED_COMPILER DOLLY_SEED_KERNEL DOLLY_RUST_SEED DOLLY_GO_SEED; do
    url="${seed}_URL" sha256="${seed}_SHA256"
    asset=".cache/${!url##*/}"
    [[ "${!url}" == "https://github.com/daugasauron/dolly/releases/download/${version}/${asset#.cache/}" &&
       "$(sha256sum 2> /dev/null < "${asset}")" == "${!sha256}  -" ]] ||
      stop "${seed} is not pinned to this release's asset, or .cache lacks its bytes (docs/sources.md)"
    seeds+=("${asset}")
    digests+="   sha256:${!sha256} ${asset#.cache/}"$'\n'
  done
  # A deployment assembled without a version removes it: each the site serves is in the archive,
  # or retired beside it.
  robots="$(curl -fsS "${site}/robots.txt")" || stop "${site}/robots.txt does not say which versions the site serves"
  for live in $(sed -n 's|^Disallow: /\(v[0-9.]*\)/dist/$|\1|p' <<< "${robots}"); do
    [[ -d "${archive}/${live}" || -d "${archive}/../retired/${live}" ]] || stop "${site} serves ${live}, which ${archive} lacks"
  done
fi

step "2 no credential in the unpushed commits or the images"
git rev-parse -q --verify origin/main > /dev/null || stop "origin/main is unknown, so nothing says which commits a push would publish"
node scripts/secrets.mjs commits origin/main..HEAD || stop "a commit that a push would publish holds a credential, or its search failed"
node scripts/secrets.mjs images dist || stop "an image holds a credential, or can't be read whole"

step "3 the site is sealed from ${commit:0:8}, accepted, and is ${version}, with the domain's pages"
node scripts/site-release.mjs verify "${domain}" . ||
  stop "${domain} is not packaged from this tree: bash scripts/package-pages.sh RELEASES slopshare.dev"
# The domain's pages (scripts/package-domain.mjs) are the version's from its first deployment: a
# published one takes only more videos, so its front page could not change later.
[[ -f "${domain}/agents/index.html" ]] || stop "${domain} has not the domain's pages: bash scripts/package-pages.sh RELEASES slopshare.dev"
grep -q 'src="./site/front.mjs"' "${domain}/index.html" && [[ -f "${domain}/site/front.mjs" && -f "${domain}/landing/index.html" ]] && [[ -f "${domain}/images/index.html" ]] ||
  stop "${domain}'s front page is not sites/slopshare.dev/index.html, with the menu of images at images/"
# The demos with a card there to which no recording links.
cards="$(sed -n '/id="demos"/,/<\/nav>/p' "${domain}/index.html" | grep -o 'href="\./[^/"]*/' | cut -d/ -f2 | sort -u)" ||
  stop "${domain}'s front page has no demos' cards"
unfilmed="$({ grep -o 'href="\.\./[^/"]*/' "${domain}/agents/index.html" || true; } | cut -d/ -f2 | sort -u | comm -23 <(echo "${cards}") - | paste -sd' ')"

npm_dir="build/npm-${version}"
if [[ -z "${showcase}" ]]; then
  step "3 the npm packages: packed from ${commit:0:8}, installed into an empty app and booted"
  rm -rf -- "${npm_dir}"
  # The packager lists the tarballs each after those it depends on: published in that order, a
  # package npm refuses stops the publish before anything that needs it is out.
  node scripts/package-npm.mjs "${npm_dir}" > "${npm_dir}.order"
  DOLLY_NPM_PACKS="${npm_dir}" node test/npm-browser.mjs > "${npm_dir}.log" 2>&1 ||
    stop "the npm packages do not boot: ${npm_dir}.log"
fi

step "6 the deployment: every published version and ${version}${showcase:+ with its showcase}"
deployment="build/pages-${version}"
rm -rf -- "${deployment}"
exported="$(node scripts/export-cloudflare-pages.mjs "${archive}" "${deployment}" "${domain}" 2>&1)" || {
  echo "${exported}" >&2
  # A version that does not fit Pages: the oldest leaves the site first (docs/development.md).
  [[ "${exported}" != *"20,000-file limit"* ]] ||
    stop "the deployment exceeds Pages' 20,000 files: the oldest version leaves first, and the release notes say so:
   mkdir -p $(dirname -- "${archive}")/retired && mv ${archive}/$(ls "${archive}" | sort -V | head -1) $(dirname -- "${archive}")/retired/
   then run this again"
  stop "the deployment was not assembled"
}
echo "${exported}"
[[ -d "${deployment}/${version}" ]] || stop "the domain site is not ${version}"
versions="$(cd "${deployment}" && echo v*)"
step "6 every version boots from the deployment, served as Pages serves it"
node scripts/published-version.mjs boot "${deployment}" ${versions} || stop "a version does not boot from ${deployment}"

if [[ -n "${showcase}" ]]; then
cat <<COMMANDS
== checked at ${commit} ($(((SECONDS - began) / 60)) min): deployment $(find "${deployment}" -type f | wc -l) files.
   Nothing was pushed or deployed. The owner runs, in ${project_dir}:
6  with CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN set, where nothing interrupts it (an
   interrupted upload keeps nothing: never restart it):
   npx wrangler@4.129.1 pages deploy ${deployment} --project-name dolly --branch main > build/deploy-${version}-showcase.log 2>&1
7  a few megabytes each, never the whole site:
   node scripts/published-version.mjs check ${site} ${deployment} ${version}
   node scripts/published-version.mjs check https://daugasauron.com ${deployment} ${version}
   node scripts/published-version.mjs boot ${site} ${version} chromium
8  mv ${archive}/${version} build/pages-${version}-core && mv ${deployment}/${version} ${archive}/ && rm -rf ${deployment} build/pages-${version}-core
   git push origin main
   gh release edit ${version} --notes-file NOTES.md, the release's notes naming ${version}'s list as
   deployed now: $(sha256sum "${deployment}/${version}/deployment.sha256" | cut -d' ' -f1)
   Then the next version: DOLLY_VERSION in page/version.mjs, the one line that names it.
COMMANDS
  exit
fi
cat <<COMMANDS
== checked at ${commit} ($(((SECONDS - began) / 60)) min): deployment $(find "${deployment}" -type f | wc -l) files.
   Nothing was tagged, pushed, published or deployed. In ${project_dir}, the candidate:
   npm run serve ${releases}    its site as it will be deployed (DOLLY_PORT, 8080 by default)
   node scripts/npm-registry.mjs ${npm_dir}    its npm packages, for npm_config_registry
   Demos without a recording: ${unfilmed:-none}. Film them now, or name them as missing in the release's notes.
   A release candidate ends here. The owner runs:
4  git tag -a ${version} -m "Dolly ${version#v}" ${commit}
   git push origin main ${version}
5  gh release create ${version} ${seeds[*]} --verify-tag --title "Dolly ${version}" --notes-file NOTES.md
   NOTES.md: the release's notes, written for it, naming ${version}'s list as deployed:
   $(sha256sum "${deployment}/${version}/deployment.sha256" | cut -d' ' -f1)
   GitHub's own digests of the seeds, asked without fetching them, are the pins:
   gh release view ${version} --json assets --jq '.assets[] | .digest + " " + .name' | sort
${digests}   bash scripts/publish-npm.sh ${npm_dir}    (in a terminal: npm signs in and approves in a browser)
6  with CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN set, where nothing interrupts it (an
   interrupted upload keeps nothing: never restart it):
   npx wrangler@4.129.1 pages deploy ${deployment} --project-name dolly --branch main > build/deploy-${version}.log 2>&1
7  a few megabytes each, never the whole site:
   node scripts/published-version.mjs check ${site} ${deployment} ${version}
   node scripts/published-version.mjs check https://daugasauron.com ${deployment} ${version}
   node scripts/published-version.mjs boot ${site} ${version} chromium
8  mv ${deployment}/${version} ${archive}/ && rm -rf ${deployment}
   The missing recordings (${unfilmed:-none}) are made on ${site}/${version}/: the page, posters and videos.sha256 committed to
   sites/slopshare.dev/agents/, the videos uploaded (scripts/fetch-showcase-videos.sh):
   bash scripts/package-pages.sh ${releases} slopshare.dev && bash scripts/release-checklist.sh --showcase ${releases} ${archive}
   After it, the next version: DOLLY_VERSION in page/version.mjs.
COMMANDS
