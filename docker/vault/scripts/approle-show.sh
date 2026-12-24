#!/bin/sh
# Read-only. The role-id identifies the AppRole (like a username) and an accessor identifies a secret-id,
# but cannot be used to log in. The secret-ids themselves are never shown: Vault only returns them on creation.
. "$(dirname "$0")/lib.sh"
require_unsealed
select_role

step "[1/2] Configuration of $role"
info "role-id: $role_id"
vault_run read "auth/approle/role/$role" || die "Cannot read the configuration of $role (see the message above)"

step "[2/2] secret-id accessors of $role (dates in UTC)"
show_secret_ids || info "No secret-ids could be listed for $role (see the message above)"
