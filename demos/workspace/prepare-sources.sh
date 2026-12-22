# Sourced by scripts/prepare-image-sources.sh. The workspace's agent tools, skill and keys.
if has_image workspace-session; then
  copy_static demos/workspace/programs.js workspace/programs.js
  copy_static demos/workspace/keys workspace/keys
  copy_static demos/workspace/skills/programs/SKILL.md workspace/programs-skill.md
fi
