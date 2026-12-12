set -euo pipefail

state=$STATE_DIRECTORY

if [ -n "${CREDENTIALS_DIRECTORY:-}" ] && [ -f "$CREDENTIALS_DIRECTORY/deploy-key" ]; then
  export GIT_SSH_COMMAND="ssh -i $CREDENTIALS_DIRECTORY/deploy-key -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$state/known_hosts"
fi
head=$(git ls-remote "$GIT_URL" "refs/heads/$BRANCH" | cut -f1)
if [ -z "$head" ]; then
  echo "no $BRANCH branch at $GIT_URL" >&2
  exit 1
fi
if [ "$(cat "$state/attempted" 2>/dev/null || true)" = "$head" ]; then
  exit 0
fi

flake="git+$GIT_URL?ref=refs/heads/$BRANCH&rev=$head"
generation=$(nix flake metadata --json "$flake" | jq -r .lastModified)
mapfile -t hosts < <(nix eval --json "$flake#nixosConfigurations" --apply builtins.attrNames | jq -r '.[]')

mkdir -p "$state/roots"
pending=$state/pending
: >"$pending.tmp"
failed=()
for host in "${hosts[@]}"; do
  if [[ " ${SKIP_HOSTS:-} " == *" $host "* ]]; then
    rm -f "$state/roots/$host"
    continue
  fi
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
