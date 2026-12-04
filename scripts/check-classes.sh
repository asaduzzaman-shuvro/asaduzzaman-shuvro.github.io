#!/usr/bin/env bash
# Fails the build when a colour class that the theme no longer defines comes back.
#
# Tailwind emits no CSS for a colour it doesn't know, so such a class fails silently: the
# element falls back to inherited styles. That is how the old neon theme's `lime` left the
# project cards with a transparent focus ring and the 404 button black on black. The tokens
# live in the `@theme` block of src/styles/global.css; use those (fg, muted, faint, line,
# accent-400/500/600, on-accent) instead of the names below.
#
# Runs as `prebuild`, so `npm run build` and every script that builds (zip, deploy, cv,
# apply, banner) stop here first.
set -uo pipefail
cd "$(dirname "$0")/.."

# lime, mono-label: the neon-brutalist theme. slate: stock Tailwind greys (and prose-slate).
# accent-50/700: shades the accent scale never had.
pattern='-(lime|slate)([^a-z0-9-]|-[0-9]|$)|-accent-(50|700)([^0-9]|$)|mono-label'

matches=$(grep -rnE \
  --include='*.astro' --include='*.ts' --include='*.tsx' --include='*.js' --include='*.mjs' --include='*.css' \
  -e "$pattern" src)

if [[ -n "$matches" ]]; then
  echo "check-classes: these classes are not defined in the theme, so they render nothing:" >&2
  echo "$matches" >&2
  echo "Use the @theme tokens in src/styles/global.css instead." >&2
  exit 1
fi
echo "check-classes: ok"
