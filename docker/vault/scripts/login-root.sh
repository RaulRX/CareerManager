#!/bin/sh
. "$(dirname "$0")/lib.sh"
require_unsealed

step "[1/2] Log in with the root token"
login_with_retries

step "[2/2] Current session"
show_session || exit 1
printf '\nYou are working with the token above until you change it. When you finish: make logout\n'
