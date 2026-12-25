# Sourced by scripts/prepare-image-sources.sh.
if has_image pi; then
  copy_static demos/pi/pi.c default/commands/pi.c
  node scripts/build-source-tar.mjs "${static_dir}/default/pi-npm.tar" "$(node demos/pi/prepare-pi-npm.mjs)" /tmp/pi-npm
fi
if has_image pi-desktop; then
  copy_static demos/pi/desktop/x11-shot.c pi-desktop/x11-shot.c
  copy_static demos/pi/desktop/desktop.js pi-desktop/desktop.js
fi
if has_image pi-dolly; then
  copy_static demos/pi/dolly-tools.js default/pi/dolly-tools.js
  copy_static demos/pi/ask-user.js default/pi/ask-user.js
  copy_static demos/pi/SYSTEM.md default/pi/SYSTEM.md
  copy_static demos/pi/settings.json default/pi/settings.json
  copy_static demos/pi/dolly-theme.json default/pi/dolly-theme.json
  copy_static demos/pi/skills/dolly/SKILL.md default/pi/dolly-skill.md
  node demos/pi/openrouter-claude.mjs "$(node demos/pi/prepare-pi-npm.mjs)" > "${staging}/pi-models.json"
  copy_static "${staging}/pi-models.json" default/pi/models.json
fi
if has_image pi-durable; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh pi_durable)" pi-durable/pi-durable-1.10.0.tgz
  copy_static "$(bash scripts/fetch-pinned-archive.sh pi_chord)" pi-durable/chord-1.10.0.tgz
  copy_static demos/pi/durable/pi-durable.mjs pi-durable/pi-durable.mjs
fi
if has_image pi-roam; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh pi_roam)" pi-roam/pi-roam-0.1.2.tgz
fi
