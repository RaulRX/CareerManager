#!/bin/sh
. "$(dirname "$0")/lib.sh"
require_unsealed

step "Defined AppRoles"
list_approles || die "Cannot list the AppRoles (see the message above). Are you logged in? make login"
