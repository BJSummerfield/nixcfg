umask 077

b64url() {
  openssl base64 -A | tr '+/' '-_' | tr -d '='
}

key=$(printf '%s\n%s' "$INSTALLATION_ID" "$TOKEN_REQUEST" | sha256sum | cut -c1-16)
cache="$RUNTIME_DIRECTORY/token-$key.json"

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

header=$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | b64url)
payload=$(
  jq -jcn \
    --argjson iat "$((now - 60))" \
    --argjson exp "$((now + 540))" \
    --arg iss "$APP_ID" \
    '{iat: $iat, exp: $exp, iss: $iss}' | b64url
)
signature=$(
  printf '%s.%s' "$header" "$payload" |
    openssl dgst -sha256 -sign "$CREDENTIALS_DIRECTORY/app-key" -binary | b64url
)

response=$(
  curl --fail --silent --show-error --max-time 20 \
    --request POST \
    --header "Authorization: Bearer $header.$payload.$signature" \
    --header "Accept: application/vnd.github+json" \
    --header "X-GitHub-Api-Version: 2022-11-28" \
    --data "$TOKEN_REQUEST" \
    "${GITHUB_API:-https://api.github.com}/app/installations/$INSTALLATION_ID/access_tokens"
)
token=$(jq -er .token <<<"$response")
expires=$(date -d "$(jq -er .expires_at <<<"$response")" +%s)

jq -n --arg token "$token" --argjson expires "$expires" \
  '{token: $token, expires: $expires}' >"$cache.tmp"
mv "$cache.tmp" "$cache"
printf '%s\n' "$token"
