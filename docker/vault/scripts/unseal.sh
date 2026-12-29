#!/bin/sh
. "$(dirname "$0")/lib.sh"

for key in 1 2 3; do
  check_seal
  [ "$seal_code" -eq 0 ] && break
  step "[$key/3] Enter an unseal key (each one must be different)"
  vault_prompt operator unseal || die "Vault rejected the key (see the message above)"
done

check_seal
[ "$seal_code" -eq 0 ] || die "Vault is still sealed: a key was wrong or repeated. Run it again"
step "Vault is unsealed"
