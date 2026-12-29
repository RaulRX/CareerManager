#!/bin/sh
. "$(dirname "$0")/lib.sh"
require_unsealed
select_role

step "secret-ids of $role (dates in UTC)"
show_secret_ids || die "No secret-ids could be listed for $role (see the message above)"
