umask 077
export STEPPATH="$RUNTIME_DIRECTORY/step"

cache="$RUNTIME_DIRECTORY/token.json"

exec 9>"$RUNTIME_DIRECTORY/lock"
flock 9

now=$(date +%s)
if [ -s "$cache" ]; then
  cached_expires=$(jq -r '.expires // 0' "$cache" 2>/dev/null || echo 0)
  if [ "$((cached_expires - now))" -gt 300 ]; then
    jq -r .token "$cache"
    exit 0
  fi
fi

expires=$((now + 3600))
token=$(
  step crypto jwt sign \
    --key "$CREDENTIALS_DIRECTORY/signing-key" \
    --iss "$ISSUER" \
    --aud "$AUDIENCE" \
    --sub "$SUBJECT" \
    --nbf "$now" \
    --exp "$expires"
)

jq -n --arg token "$token" --argjson expires "$expires" \
  '{token: $token, expires: $expires}' >"$cache.tmp"
mv "$cache.tmp" "$cache"
printf '%s\n' "$token"
