#!/usr/bin/env bash
# Renders every app of the catalog with this checkout of the module and with <base>, for every
# environment the app has, and prints the difference. An app this checkout cannot render fails
# the check; a changed render is only shown (it may be the point of the change).
#
#   scripts/check-apps.sh [<base-ref>]    default origin/main
#
# Needs cue, jq, git, curl and the network: the catalog (gitops/catalog.json) and the apps' public
# repositories. The apps' deploy/*.cue are copied into apps-check/<app>/ (git-ignored) of both
# trees, where "github.com/homelab-selfuryon/platform-kit/app" is the package of that tree.
set -euo pipefail
cd "$(dirname "$0")/.."
base=${1:-origin/main}
org=homelab-selfuryon
here=$PWD
work=$(mktemp -d)
cleanup() {
  git worktree remove --force "$work/base" 2>/dev/null || true
  rm -rf "$work" "$here/apps-check"
}
trap cleanup EXIT

git worktree add -q --detach "$work/base" "$base"
apps=$(curl -fsSL "https://raw.githubusercontent.com/${org}/gitops/main/catalog.json" |
  jq -r '.apps | to_entries[] | "\(.key) \(.value.envs | join(" "))"')

fail=0 changed=0
while read -r app envs; do
  [[ -n $app ]] || continue
  if ! git clone -q --depth 1 "https://github.com/${org}/${app}.git" "$work/src/$app" 2>/dev/null; then
    echo "SKIP: ${app}: no repository yet (onboarding not applied)"
    continue
  fi
  for tree in "$here" "$work/base"; do
    mkdir -p "$tree/apps-check/$app"
    cp "$work/src/$app"/deploy/*.cue "$tree/apps-check/$app/"
    rm -f "$tree/apps-check/$app/context_gen.cue"
  done
  for env in $envs; do
    pr=""
    [[ $env == preview ]] && pr=1
    for side in base new; do
      tree=$here
      [[ $side == base ]] && tree=$work/base
      scripts/ctx.sh "$tree/apps-check/$app" "$env" $pr
      if ! (cd "$tree" && cue export "./apps-check/$app" -e manifestsYAML --out text) \
        >"$work/$app-$env-$side.yaml" 2>"$work/err"; then
        if [[ $side == new ]]; then
          echo "FAIL: ${app}/${env} does not render with this change:"
          cat "$work/err"
          fail=1
        else
          echo "(${base} cannot render ${app}/${env})" >"$work/$app-$env-$side.yaml"
        fi
      fi
    done
    if ! diff -u --label "${app}/${env} (${base})" --label "${app}/${env} (this change)" \
      "$work/$app-$env-base.yaml" "$work/$app-$env-new.yaml"; then
      changed=1
    fi
  done
done <<<"$apps"

if [[ $fail == 1 ]]; then
  echo "== an app does not render with this change"
  exit 1
fi
if [[ $changed == 1 ]]; then
  echo "== the render of an app changes (see the diff above)"
else
  echo "== no app's render changes"
fi
