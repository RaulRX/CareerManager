#!/bin/sh
. "$(dirname "$0")/lib.sh"
require_unsealed

step "Select the policy"
if [ -z "${policy:-}" ]; then
  list_policies || die "Cannot list the policies (see the message above). Are you logged in? make login"
  printf '\nPolicy: '
  read -r policy
fi
[ -n "$policy" ] || die "A policy name is required"
info "Policy: $policy"

step "Rules of $policy"
if [ "$policy" = root ]; then
  info "root is built into Vault: it has no rules to read and allows everything"
  exit 0
fi
vault_run policy read "$policy" ||
  die "Cannot read the policy \"$policy\" (see the message above). Check its name with: make policy-list"
