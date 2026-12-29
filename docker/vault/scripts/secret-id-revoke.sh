#!/bin/sh
# Revokes one secret-id of an AppRole. It never revokes the last valid one.
. "$(dirname "$0")/lib.sh"
require_unsealed
select_role

step "[1/4] secret-ids of $role (dates in UTC)"
show_secret_ids || die "No secret-ids could be listed for $role (see the message above)"
if [ "$valid_count" -lt 2 ]; then
  printf '\n'
  info "$role has $valid_count valid secret-id(s) and at least 2 are needed. Nothing has been revoked"
  info "Create a new one first (docs/vault-agent-secret-id.md, section 3)"
  exit 0
fi

step "[2/4] Choose the one to revoke"
info "Whoever is using it will not be able to log in again. The newest is usually the one in use."
printf '\nNumber (empty to cancel): '
read -r number
case "$number" in
  '') info "Cancelled. Nothing has changed"; exit 0 ;;
  0* | *[!0-9]*) die "\"$number\" is not a number of the list. Nothing has changed" ;;
esac
accessor=$(printf '%s\n' "$accessors" | sed -n "${number}p")
[ -n "$accessor" ] || die "\"$number\" is not a number of the list. Nothing has changed"
confirm "Revoke [$number] $accessor of $role? It cannot be undone" || { info "Cancelled. Nothing has changed"; exit 0; }

step "[3/4] Revoke the secret-id"
vault_run write "auth/approle/role/$role/secret-id-accessor/destroy" secret_id_accessor="$accessor" ||
  die "The secret-id was not revoked (see the message above)"
info "Remaining secret-ids:"
revoked=$accessor
show_secret_ids || die "Cannot check the result (see the message above)"
if printf '%s\n' "$accessors" | grep -qxF "$revoked"; then die "$revoked is still in the list: it was not revoked"; fi
info "$revoked is no longer in the list"

step "[4/4] Tokens already issued (optional)"
info "Tokens obtained with that secret-id are still valid until they expire."
info "If it was leaked, revoke them too. This needs root and affects EVERY AppRole:"
info "the CareerManager application must be restarted afterwards."
confirm "Revoke all the tokens issued by AppRole?" || { info "Tokens not revoked"; exit 0; }
vault_run token revoke -mode=path auth/approle ||
  die "Tokens not revoked (see the message above). The secret-id is revoked. If it is a permission error: make login-root"
info "Tokens revoked"
