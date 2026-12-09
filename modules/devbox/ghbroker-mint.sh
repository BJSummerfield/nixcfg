b64url() {
  openssl base64 -A | tr '+/' '-_' | tr -d '='
}

now=$(date +%s)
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

curl --fail --silent --show-error --max-time 20 \
  --request POST \
  --header "Authorization: Bearer $header.$payload.$signature" \
  --header "Accept: application/vnd.github+json" \
  --header "X-GitHub-Api-Version: 2022-11-28" \
  --data "$TOKEN_REQUEST" \
  "${GITHUB_API:-https://api.github.com}/app/installations/$INSTALLATION_ID/access_tokens" |
  jq -er .token
