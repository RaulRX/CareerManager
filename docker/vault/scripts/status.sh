#!/bin/sh
# Read-only. Every section is shown even if a previous one fails.
. "$(dirname "$0")/lib.sh"

step "[1/3] Vault server"
vault_run status

step "[2/3] Current session"
show_session || info "No valid session. Run: make login"

step "[3/3] Vault Agent"
docker ps -a --filter 'name=^vault-agent$' --format '    {{.Names}}: {{.Status}}'
docker logs --tail 15 vault-agent
exit 0
