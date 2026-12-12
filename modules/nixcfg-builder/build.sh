set -euo pipefail

state=$STATE_DIRECTORY
head=$(git ls-remote "https://github.com/$REPO.git" "refs/heads/$BRANCH" | cut -f1)
if [ -z "$head" ]; then
  echo "no $BRANCH branch on $REPO" >&2
  exit 1
fi
if [ "$(cat "$state/attempted" 2>/dev/null || true)" = "$head" ]; then
  exit 0
fi

if [ -n "${LOCK_FILE:-}" ] && [ -e "$LOCK_FILE" ]; then
  exec 9<"$LOCK_FILE"
  if ! flock -n 9; then
    echo "$LOCK_FILE is held; trying again next round"
    exit 0
  fi
fi

flake="github:$REPO/$head"
generation=$(nix flake metadata --json "$flake" | jq -r .lastModified)
mapfile -t hosts < <(nix eval --json "$flake#nixosConfigurations" --apply builtins.attrNames | jq -r '.[]')

mkdir -p "$state/roots"
pending=$state/pending
: >"$pending.tmp"
failed=()
for host in "${hosts[@]}"; do
  if path=$(nix build --print-out-paths --out-link "$state/roots/$host" \
    "$flake#nixosConfigurations.$host.config.system.build.toplevel"); then
    printf '%s %s %s %s\n' "$host" "$path" "$head" "$generation" >>"$pending.tmp"
  else
    failed+=("$host")
  fi
done
mv "$pending.tmp" "$pending"

if [ -s "$pending" ]; then
  systemctl start "$PUBLISH_UNIT"
fi
echo "$head" >"$state/attempted"

if [ "${#failed[@]}" -gt 0 ]; then
  echo "$head: failed to build ${failed[*]}" >&2
  exit 1
fi
