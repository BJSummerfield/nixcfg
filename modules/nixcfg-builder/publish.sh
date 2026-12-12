set -euo pipefail

creds=$CREDENTIALS_DIRECTORY
id=$(sed -n 's/^AWS_ACCESS_KEY_ID=//p' "$creds/garage-env")
secret=$(sed -n 's/^AWS_SECRET_ACCESS_KEY=//p' "$creds/garage-env")
export AWS_ACCESS_KEY_ID=$id AWS_SECRET_ACCESS_KEY=$secret

mapfile -t paths < <(cut -d' ' -f2 "$PENDING")
nix copy --to "s3://$BUCKET?endpoint=$ENDPOINT&scheme=http&region=$REGION&secret-key=$creds/signing-key" \
  "${paths[@]}"

while read -r host path commit generation; do
  jq -n --arg host "$host" --arg path "$path" --arg commit "$commit" --argjson generation "$generation" \
    '{host: $host, generation: $generation, commit: $commit, storePath: $path}' |
    curl -fsS --aws-sigv4 "aws:amz:$REGION:s3" -K <(printf 'user = "%s:%s"\n' "$id" "$secret") \
      -H 'Content-Type: application/json' -T - "http://$ENDPOINT/$BUCKET/hosts/$host.json"
done <"$PENDING"
