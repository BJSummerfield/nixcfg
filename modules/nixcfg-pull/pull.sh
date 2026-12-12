set -euo pipefail

state=$STATE_DIRECTORY
id=$(cat "$KEY_ID_FILE")
secret=$(cat "$SECRET_KEY_FILE")

pointer=$(curl -fsS --aws-sigv4 "aws:amz:$REGION:s3" -K <(printf 'user = "%s:%s"\n' "$id" "$secret") \
  "$ENDPOINT/$BUCKET/hosts/$HOST.json")
path=$(jq -r .storePath <<<"$pointer")
generation=$(jq -r .generation <<<"$pointer")
commit=$(jq -r .commit <<<"$pointer")

if [[ "$path" != /nix/store/* ]] || ! [[ "$generation" =~ ^[0-9]+$ ]]; then
  echo "malformed pointer for $HOST: $pointer" >&2
  exit 1
fi

applied=$(cat "$state/generation" 2>/dev/null || echo 0)
if [ "$generation" -lt "$applied" ]; then
  echo "refusing generation $generation ($commit): older than applied generation $applied" >&2
  exit 1
fi
if [ "$generation" -eq "$applied" ]; then
  echo "already at generation $generation ($commit)"
  exit 0
fi

nix-store --realise "$path" >/dev/null

booted=$(readlink /run/booted-system/{initrd,kernel,kernel-modules})
wanted=$(readlink "$path"/{initrd,kernel,kernel-modules})
if [ "$ALLOW_REBOOT" = 1 ] && [ "$booted" != "$wanted" ]; then
  nixos-rebuild boot --store-path "$path"
  echo "$generation" >"$state/generation"
  echo "installed generation $generation ($commit), rebooting into a new kernel: $path"
  systemctl reboot
else
  nixos-rebuild switch --store-path "$path"
  echo "$generation" >"$state/generation"
  echo "switched to generation $generation ($commit): $path"
fi
