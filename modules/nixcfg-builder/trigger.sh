set -euo pipefail

while IFS= read -r -t 5 line; do
  [ "${line%$'\r'}" = "" ] && break
done
printf 'HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n'
systemctl start --no-block "$BUILD_UNIT"
