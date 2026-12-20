#!/bin/bash
set -eu
source ./jwt-secret.sh
unset JWT_SECRET
dir=$(mktemp -d)
trap 'rm -f "$dir/first" "$dir/second" "$dir/parallel"; rmdir "$dir"' EXIT

setup_jwt_secret "$dir/first"
[[ -n $(find "$dir/first" -perm 0600) ]]
first=$(cat "$dir/first")
[[ $first =~ ^[[:xdigit:]]{64}$ ]]
setup_jwt_secret "$dir/first"
[[ $(cat "$dir/first") == "$first" ]]
JWT_SECRET="" setup_jwt_secret "$dir/second"
[[ $(cat "$dir/second") != "$first" ]]

JWT_SECRET="0x$first" setup_jwt_secret "$dir/second"
chmod 640 "$dir/second"
JWT_SECRET="0x$first" setup_jwt_secret "$dir/second"
JWT_SECRET=$(printf '%s' "$first" | tr 'a-f' 'A-F') setup_jwt_secret "$dir/second"
[[ -n $(find "$dir/second" -perm 0640) ]]
if JWT_SECRET=invalid setup_jwt_secret "$dir/second" 2>/dev/null; then exit 1; fi
[[ $(cat "$dir/second") == "0x$first" ]]

setup_jwt_secret "$dir/parallel" &
pid=$!
setup_jwt_secret "$dir/parallel"
parallel=$(cat "$dir/parallel")
wait "$pid"
[[ $(cat "$dir/parallel") == "$parallel" ]]

printf '%s\000' "$first" > "$dir/second"
if setup_jwt_secret "$dir/second" 2>/dev/null; then exit 1; fi
printf 'malformed' > "$dir/second"
if setup_jwt_secret "$dir/second" 2>/dev/null; then exit 1; fi
[[ $(cat "$dir/second") == malformed ]]
