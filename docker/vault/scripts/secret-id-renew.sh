#!/bin/sh
# Guided renewal of the infra-agent secret-id: stop the agent -> revoke the current one -> create another -> start.
# It explains every step and waits for an answer before doing it. The texts are in Spanish on purpose.
# Unlike secret-id-revoke, it may revoke the only secret-id, because it creates another one right after.
# Local environment only: it writes the secret-id in the folder mounted by the vault-agent container.
. "$(dirname "$0")/lib.sh"

role=infra-agent
role_path="auth/approle/role/$role"
approle_dir="$(dirname "$0")/../agent/approle"
secret_file="$approle_dir/secret-id"
compose_file="$(dirname "$0")/../../../compose.yaml"

# What the user must know if the script ends at this point. Updated after every step.
situation="todo sigue como estaba: no se ha cambiado nada."

fail() { printf '\nERROR: %s\nSituación: %s\n' "$1" "$situation" >&2; exit 1; }
trap 'printf "\n\nInterrumpido. Situación: %s\n" "$situation" >&2; exit 130' INT

# Waits for an explicit answer. End of input counts as "no".
ask() {
  while :; do
    printf '\n%s [s] sí  [n] no: ' "$1"
    read -r answer || { printf '\n'; return 1; }
    case "$answer" in s | S) return 0 ;; n | N) return 1 ;; *) info "Responde s o n" ;; esac
  done
}

# printf pads by bytes, and an accented letter takes two
explain() {
  case "$1" in *é* | *á*) printf '    %-10s %s\n' "$1" "$2" ;; *) printf '    %-9s %s\n' "$1" "$2" ;; esac
}

agent_running() { [ "$(docker inspect -f '{{.State.Running}}' vault-agent 2>/dev/null)" = true ]; }

start_agent() {
  printf '    $ docker compose up -d vault-agent\n' >&2
  docker compose -f "$compose_file" up -d vault-agent
}

# Leaving before revoking is harmless, but the agent is stopped: offer to start it again
leave_with_agent_stopped() {
  if ask "El agente está parado y su secret-id no ha cambiado. ¿Lo arranco de nuevo?"; then
    start_agent || fail "No se ha podido arrancar el agente (mira el mensaje de arriba)."
    info "Agente arrancado"
  else
    info "Agente parado. Para arrancarlo: docker compose up -d vault-agent"
  fi
  exit 0
}

is_uuid() { printf '%s\n' "$1" | grep -Eq '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'; }

# Shows the accessors of the role. "No value found" only means that there are none left.
show_accessors() {
  printf '    $ vault list %s/secret-id\n' "$role_path" >&2
  if listed=$(docker exec vault vault list "$role_path/secret-id" 2>&1); then
    listed=$(printf '%s\n' "$listed" | sed '1,2d')
    printf '%s\n' "$listed" | sed 's/^/    - /'
  else
    case "$listed" in
      *"No value found"*) listed=""; info "(ninguno)" ;;
      *) printf '%s\n' "$listed" >&2; return 1 ;;
    esac
  fi
}

# ---------------------------------------------------------------------------------------------------
step "PASO 0 de 4 · Comprobaciones (solo lectura)"
info "Después de revocar no hay vuelta atrás, así que antes se comprueba que todo lo demás va a funcionar."
require_unsealed
info "[ok] Vault está desellado"

{ [ -d "$approle_dir" ] && [ -w "$approle_dir" ]; } || fail "No se puede escribir en la carpeta $approle_dir"
if [ -e "$secret_file" ] && [ ! -w "$secret_file" ]; then fail "No se puede escribir en $secret_file"; fi
info "[ok] Se puede escribir en el fichero secret-id"

for path in "$role_path/secret-id" "$role_path/secret-id/lookup" "$role_path/secret-id-accessor/lookup" "$role_path/secret-id-accessor/destroy"; do
  capabilities=$(vault_run token capabilities "$path") || fail "No hay una sesión válida. Entra con: make login"
  case "$capabilities" in
    *root* | *update*) ;;
    *) fail "Tu sesión no tiene permiso sobre $path (tiene: $capabilities). Entra con otro usuario: make login" ;;
  esac
done
info "[ok] Tu sesión puede crear, consultar y revocar secret-id"

role_id=$(vault_run read -field=role_id "$role_path/role-id") || fail "No se puede leer el AppRole $role."
if locked_users=$(vault_run read -format=json sys/locked-users); then
  if printf '%s\n' "$locked_users" | grep -qF "\"$role_id\""; then
    fail "$role está bloqueado por intentos fallidos. Desbloquéalo antes: make approle-unlock role=$role"
  fi
  info "[ok] $role no está bloqueado"
else
  info "[aviso] Tu sesión no puede consultar los bloqueos. Si al final el agente recibe un 403:"
  info "        make login-root y make approle-unlock role=$role"
fi

# The secret-id travels through stdin: it never appears on screen nor in the process arguments
current=""
if [ -s "$secret_file" ]; then
  printf '    $ vault write -field=secret_id_accessor %s/secret-id/lookup secret_id=-   (leído del fichero)\n' "$role_path" >&2
  current=$(tr -d '\r\n' <"$secret_file" |
    docker exec -i vault vault write -field=secret_id_accessor "$role_path/secret-id/lookup" secret_id=-)
  # For an unknown secret-id Vault may answer "Success!" without data, instead of an accessor
  is_uuid "$current" || current=""
fi

printf '\n'
if [ -n "$current" ]; then
  details=$(vault_run write "$role_path/secret-id-accessor/lookup" secret_id_accessor="$current") ||
    fail "No se puede consultar el secret-id actual."
  expires=$(describe_expiration "$(printf '%s\n' "$details" | awk '$1 == "expiration_time" { print $2 }')" |
    sed 's/EXPIRED/CADUCADO/; s/ left)/ restantes)/; s/^never$/nunca/')
  info "secret-id que usa el agente ahora:"
  info "  accessor: $current"
  info "  caduca:   $expires"
else
  info "El secret-id del fichero ya no es válido en Vault (caducado, revocado o mal copiado)."
fi
if agent_running; then info "vault-agent: en marcha"; else info "vault-agent: parado"; fi

# ---------------------------------------------------------------------------------------------------
step "PASO 1 de 4 · Parar vault-agent"
if agent_running; then
  explain "Qué:" "parar el contenedor vault-agent. Los demás contenedores siguen en marcha."
  explain "Por qué:" "si siguiera reintentando con un secret-id revocado, Vault bloquearía el AppRole."
  explain "Comando:" "docker stop vault-agent"
  explain "Ojo:" "se puede deshacer arrancándolo de nuevo."
  ask "¿Paro el agente?" || { info "Has salido: $situation"; exit 0; }
  docker stop vault-agent || fail "No se ha podido parar el agente (mira el mensaje de arriba)."
  if agent_running; then fail "El agente sigue en marcha."; fi
  info "Resultado: agente parado"
else
  info "No hace falta: el agente ya está parado."
fi
situation="el agente está parado, pero su secret-id no ha cambiado. Para arrancarlo: docker compose up -d vault-agent"

# ---------------------------------------------------------------------------------------------------
step "PASO 2 de 4 · Revocar el secret-id actual"
if [ -n "$current" ]; then
  explain "Qué:" "destruir en Vault el secret-id que usa $role."
  explain "Por qué:" "así deja de servir, aunque alguien tenga una copia."
  explain "Cuál:" "accessor $current, caduca: $expires"
  explain "Comando:" "vault write $role_path/secret-id-accessor/destroy secret_id_accessor=$current"
  explain "Ojo:" "NO se puede deshacer. Desde aquí, el agente no podrá entrar hasta completar el paso 3."
  ask "¿Revoco este secret-id?" || leave_with_agent_stopped
  vault_run write "$role_path/secret-id-accessor/destroy" secret_id_accessor="$current" ||
    fail "No se ha revocado (mira el mensaje de arriba)."
  situation="el secret-id anterior está revocado y el agente, parado y sin credencial válida. Para retomarlo: make secret-id-renew (continuará por el paso 3)."
  info "Resultado: secret-id que quedan en $role:"
  show_accessors || fail "No se puede comprobar el resultado."
  if printf '%s\n' "$listed" | grep -qxF "$current"; then
    situation="el agente está parado y el secret-id anterior sigue en la lista de Vault."
    fail "$current sigue en la lista: no se ha revocado."
  fi
else
  info "No hay nada que revocar: el secret-id del fichero ya no es válido."
  info "secret-id que tiene $role ahora mismo:"
  show_accessors || fail "No se pueden consultar los secret-id."
  situation="el agente está parado y sin credencial válida. Para retomarlo: make secret-id-renew"
fi
if [ -n "$listed" ]; then
  info "Los de la lista no son el del fichero y no se tocan. Si sobran: make secret-id-revoke role=$role"
fi

# ---------------------------------------------------------------------------------------------------
step "PASO 3 de 4 · Generar el nuevo y sustituirlo"
explain "Qué:" "crear otro secret-id y escribirlo directamente en docker/vault/agent/approle/secret-id."
explain "Por qué:" "el agente lee ese fichero al arrancar. No se muestra en pantalla: verás su accessor."
explain "Comando:" "vault write -f $role_path/secret-id"
explain "Ojo:" "sobrescribe el fichero. Su contenido actual ya no sirve."
question="¿Genero el nuevo y sustituyo el fichero?"
while :; do
  ask "$question" || { printf '\n'; info "Has salido: $situation"; exit 0; }
  if created=$(vault_run write -f "$role_path/secret-id"); then
    new_secret=$(printf '%s\n' "$created" | awk '$1 == "secret_id" { print $2 }')
    new_accessor=$(printf '%s\n' "$created" | awk '$1 == "secret_id_accessor" { print $2 }')
    if is_uuid "$new_secret" && is_uuid "$new_accessor"; then break; fi
    info "La respuesta de Vault no contiene un secret-id reconocible"
  fi
  question="No se ha generado (mira el mensaje de arriba). ¿Lo intento otra vez?"
done
created=""
printf '%s' "$new_secret" >"$secret_file"
if [ "$(cat "$secret_file")" != "$new_secret" ]; then
  fail "El nuevo secret-id se ha creado (accessor $new_accessor), pero no se ha podido guardar en el fichero. Vuelve a ejecutar make secret-id-renew y revoca después ese accessor."
fi
new_secret=""
situation="el secret-id nuevo ya está en el fichero y solo falta arrancar el agente: docker compose up -d vault-agent"
details=$(vault_run write "$role_path/secret-id-accessor/lookup" secret_id_accessor="$new_accessor")
expires=$(describe_expiration "$(printf '%s\n' "$details" | awk '$1 == "expiration_time" { print $2 }')" |
  sed 's/ left)/ restantes)/; s/^never$/nunca/')
info "Resultado: fichero sustituido"
info "  accessor nuevo: $new_accessor"
info "  caduca:         $expires"

# ---------------------------------------------------------------------------------------------------
step "PASO 4 de 4 · Arrancar vault-agent y comprobar"
explain "Qué:" "arrancar el agente y esperar a que entre en Vault con el secret-id nuevo."
explain "Por qué:" "es la única prueba real de que el cambio funciona."
explain "Comando:" "docker compose up -d vault-agent"
explain "Ojo:" "si no consigue entrar, te propondré pararlo para que no bloquee el AppRole."
ask "¿Arranco el agente?" || { printf '\n'; info "Has salido: $situation"; exit 0; }
start_agent || fail "No se ha podido arrancar el agente (mira el mensaje de arriba)."

# Docker's own start time: the clock of the host may differ from the one of the containers
started_at=$(docker inspect -f '{{.State.StartedAt}}' vault-agent)
printf '    Esperando a que se autentique'
result=timeout
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  logs=$(docker logs --since "$started_at" vault-agent 2>&1)
  case "$logs" in
    *"authentication successful"*) result=ok; break ;;
    *"error authenticating"*) result=error; break ;;
  esac
  printf '.'
  sleep "${POLL_SECONDS:-2}"
done
printf '\n'

if [ "$result" != ok ]; then
  printf '%s\n' "$logs" | tail -n 15
  situation="el secret-id nuevo está en el fichero, pero el agente no ha confirmado que pueda entrar. Causas y soluciones: docs/vault-agent-secret-id.md, sección 1."
  if ask "El agente no se ha autenticado. ¿Lo paro para que no siga reintentando?"; then docker stop vault-agent; fi
  fail "No se ha podido comprobar el secret-id nuevo."
fi

info "Resultado: el agente se ha autenticado con el secret-id nuevo"
step "Renovación terminada"
if [ -n "$current" ]; then info "Revocado: $current"; fi
info "En uso:   $new_accessor"
info "Caduca:   $expires"
