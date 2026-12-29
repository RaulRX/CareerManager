# Shared helpers, sourced by the other scripts.

# Git Bash / Cmder: do not rewrite arguments that look like Unix paths
export MSYS_NO_PATHCONV=1

step() { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

# Runs a Vault command showing it first. The trace goes to stderr, so the output can still be captured,
# and Vault's own errors are never hidden.
vault_run() {
  printf '    $ vault %s\n' "$*" >&2
  docker exec vault vault "$@"
}

# Same, for commands that ask for a secret at a hidden prompt
vault_prompt() {
  printf '    $ vault %s\n' "$*" >&2
  docker exec -it vault vault "$@"
}

# Runs "vault login" with the given arguments, asking for the secret again if it fails.
# 3 attempts: below the 5 failures that make Vault lock a user for 15 minutes.
# -no-print: "vault login" would otherwise show the token on screen.
login_with_retries() {
  max_attempts=3
  attempt=1
  while ! vault_prompt login -no-print "$@"; do
    [ "$attempt" -lt "$max_attempts" ] || die "Login failed after $max_attempts attempts (see the messages above)"
    require_unsealed   # if Vault has gone down or sealed, asking again is pointless
    attempt=$((attempt + 1))
    printf '\n'
    info "Login failed. Attempt $attempt of $max_attempts"
  done
}

# Anything but an explicit "y" means no
confirm() {
  printf '\n%s [y/N] ' "$1"
  read -r answer
  case "$answer" in y | Y) return 0 ;; *) return 1 ;; esac
}

# "vault status" exit codes: 0 = unsealed, 2 = sealed, anything else = error (e.g. container stopped)
# Leaves the exit code in $seal_code, and shows the output only if it is an error.
check_seal() {
  status_output=$(docker exec vault vault status 2>&1)
  seal_code=$?
  case $seal_code in
    0 | 2) ;;
    *)
      printf '%s\n' "$status_output" >&2
      die "Vault is not reachable. Start it from the project root: docker compose up -d vault"
      ;;
  esac
}

require_unsealed() {
  check_seal
  [ "$seal_code" -eq 0 ] || die "Vault is sealed. Run: make unseal"
}

# Shows who is logged in. The token itself is filtered out.
show_session() {
  session=$(vault_run token lookup) || return 1
  printf '%s\n' "$session" | awk '$1 ~ /^(display_name|policies|ttl|expire_time)$/ { print "    " $0 }'
}

list_approles() {
  approles=$(vault_run list auth/approle/role) || return 1
  printf '%s\n' "$approles" | sed '1,2d; s/^/    - /'
}

list_policies() {
  policies=$(vault_run policy list) || return 1
  printf '%s\n' "$policies" | sed 's/^/    - /'
}

# Uses role=<name> or asks for it. Leaves the name in $role and its role-id in $role_id.
select_role() {
  step "Select the AppRole"
  if [ -z "${role:-}" ]; then
    list_approles || die "Cannot list the AppRoles (see the message above). Are you logged in? make login"
    printf '\nAppRole: '
    read -r role
  fi
  [ -n "$role" ] || die "An AppRole name is required"
  role_id=$(vault_run read -field=role_id "auth/approle/role/$role/role-id") ||
    die "Cannot read the AppRole \"$role\" (see the message above). Check its name with: make approle-list"
  info "AppRole: $role"
}

# Prints "never", "EXPIRED" or the date with the time left
describe_expiration() {
  case "$1" in 0001-*) echo "never"; return ;; esac
  seconds_left=$(($(date -u -d "$1" +%s) - $(date -u +%s)))
  if [ "$seconds_left" -le 0 ]; then
    echo "$1 (EXPIRED)"
  else
    echo "$1 ($((seconds_left / 86400))d $((seconds_left % 86400 / 3600))h left)"
  fi
}

# Shows the secret-ids of $role, numbered. They are identified by accessor, which cannot be used to log in.
# Leaves the list in $accessors and how many are still valid in $valid_count.
show_secret_ids() {
  accessors=$(vault_run list "auth/approle/role/$role/secret-id") || return 1
  accessors=$(printf '%s\n' "$accessors" | sed '1,2d')
  position=0
  valid_count=0
  for accessor in $accessors; do
    position=$((position + 1))
    if ! details=$(vault_run write "auth/approle/role/$role/secret-id-accessor/lookup" secret_id_accessor="$accessor"); then
      info "[$position] accessor: $accessor  (lookup failed, see the message above)"
      continue
    fi
    created=$(printf '%s\n' "$details" | awk '$1 == "creation_time" { print $2 }')
    expires=$(describe_expiration "$(printf '%s\n' "$details" | awk '$1 == "expiration_time" { print $2 }')")
    info "[$position] accessor: $accessor"
    info "    created:  $created"
    info "    expires:  $expires"
    case "$expires" in *EXPIRED*) ;; *) valid_count=$((valid_count + 1)) ;; esac
  done
}
