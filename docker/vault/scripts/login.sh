#!/bin/sh
. "$(dirname "$0")/lib.sh"
require_unsealed

if [ -z "${user:-}" ]; then
  printf 'Username: '
  read -r user
fi
[ -n "$user" ] || die "A username is required"

step "[1/2] Log in as $user"
login_with_retries -method=userpass username="$user"

step "[2/2] Current session"
show_session
