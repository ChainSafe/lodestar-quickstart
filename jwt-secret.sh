#!/bin/bash

read_jwt_secret() {
  # Bash command substitution silently drops NULs. Make them fail hex validation.
  LC_ALL=C tr '\000' '?' < "$1"
}

normalize_jwt_secret() {
  printf '%s' "${1#0x}" | tr 'A-F' 'a-f'
}

check_jwt_secret() {
  local secret=$1 fingerprint
  if [[ ! $secret =~ ^(0x)?[[:xdigit:]]{64}$ ]]; then
    echo "Expected a 32-byte JWT secret in hex" >&2
    return 1
  fi

  # Reject the former shared default without embedding it as a usable secret.
  fingerprint=$(normalize_jwt_secret "$secret" | openssl dgst -sha256) || return 1
  if [[ ${fingerprint##* } == 552c06aba02836b170fb718f44e01fe7badb4322a2702190de3ae3e3c58d3009 ]]; then
    echo "Retired JWT default. Stop both clients, move jwtsecret aside, unset JWT_SECRET and rerun setup." >&2
    return 1
  fi
}

# Both clients mount the same data directory, even when started separately.
setup_jwt_secret() (
  set -o pipefail
  local file=$1 secret=${JWT_SECRET:-} tmp
  if [[ -L $file || ( -e $file && ! -f $file ) ]]; then
    echo "Expected a regular file at $file" >&2
    return 1
  fi

  if [[ -z $secret ]]; then
    if [[ -f $file ]]; then
      secret=$(read_jwt_secret "$file") || return 1
      check_jwt_secret "$secret"
      return
    fi
    secret=$(openssl rand -hex 32) || return 1
  fi
  check_jwt_secret "$secret" || return 1

  # An unchanged override must not reset permissions granted to a client.
  if [[ -n ${JWT_SECRET:-} && -f $file ]]; then
    local current
    current=$(read_jwt_secret "$file") || return 1
    if [[ $(normalize_jwt_secret "$current") == "$(normalize_jwt_secret "$secret")" ]]; then
      return 0
    fi
  fi

  umask 077
  tmp=$(mktemp "$file.tmp.XXXXXXXX") || return 1
  trap 'rm -f -- "$tmp"' EXIT
  printf '%s' "$secret" > "$tmp" || return 1
  if [[ -n ${JWT_SECRET:-} ]]; then
    mv -f "$tmp" "$file" || return 1
  elif ! ln "$tmp" "$file" 2>/dev/null; then
    # Another --justEL or --justCL may have published its complete file first.
    [[ -f $file && ! -L $file ]] || return 1
    secret=$(read_jwt_secret "$file") || return 1
    check_jwt_secret "$secret" || return 1
  fi
)
