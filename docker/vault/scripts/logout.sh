#!/bin/sh
. "$(dirname "$0")/lib.sh"

step "[1/3] Current session"
if show_session; then
  step "[2/3] Revoke the token"
  if printf '%s\n' "$session" | grep -Eq '^policies .*[[ ]root[] ]'; then
    # Revoking the root token would leave Vault without it: a new one needs the unseal keys
    info "Skipped: it is a root token. Only the copy in the container is deleted"
  else
    vault_run token revoke -self || die "The token was not revoked (see the message above)"
  fi
else
  step "[2/3] Revoke the token"
  info "Skipped: there is no valid session to revoke"
fi

step "[3/3] Delete the token stored in the container"
docker exec vault sh -c 'rm -f ~/.vault-token' || die "The stored token was not deleted (see the message above)"
info "Session closed"
