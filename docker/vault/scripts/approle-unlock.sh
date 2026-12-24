#!/bin/sh
# Vault locks an AppRole for 15 minutes after 5 failed logins, and then rejects even valid credentials (403).
. "$(dirname "$0")/lib.sh"
require_unsealed

is_locked() {
  locked_users=$(vault_run read -format=json sys/locked-users) ||
    die "Cannot read the locked users (see the message above). If it is a permission error: make login-root"
  printf '%s\n' "$locked_users" | grep -qF "\"$role_id\""
}

select_role

step "[1/4] Check whether $role is locked"
if ! is_locked; then
  info "$role is not locked. Nothing to do"
  exit 0
fi
info "$role is LOCKED"

step "[2/4] Find the accessor of the AppRole auth method"
auth_methods=$(vault_run auth list) || die "Cannot list the auth methods (see the message above)"
mount_accessor=$(printf '%s\n' "$auth_methods" | awk '$1 == "approle/" { print $3 }')
[ -n "$mount_accessor" ] || die "The auth method approle/ is not enabled"
info "Accessor: $mount_accessor"

step "[3/4] Unlock"
info "Whatever logs in with $role must have a valid secret-id, or be stopped: otherwise it will lock it again."
info "For infra-agent, that is the vault-agent container (docker stop vault-agent)."
confirm "Unlock $role now?" || { info "Cancelled. Nothing has changed"; exit 0; }
vault_run write -f "sys/locked-users/$mount_accessor/unlock/$role_id" || die "Unlock failed (see the message above)"

step "[4/4] Verify"
# Vault answers "Success!" even if nothing was unlocked, so the list is the only proof
if is_locked; then die "$role is still locked"; fi
info "$role is unlocked"
