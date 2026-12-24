#!/bin/sh
. "$(dirname "$0")/lib.sh"
require_unsealed

step "Defined policies"
list_policies || die "Cannot list the policies (see the message above). Are you logged in? make login"
