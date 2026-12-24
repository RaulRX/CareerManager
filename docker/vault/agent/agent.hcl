# Vault Agent for the infrastructure containers (postgres, pgadmin).
# Authenticates with the AppRole "infra-agent" (policy careermanager-infra-agent) and renders
# each secret as a file in /vault/secrets/<consumer> (one tmpfs volume per consumer: postgres, pgadmin).

log_level = "info"

vault {
  # Service name of the Vault server on secrets-network. No TLS: local environment only.
  address = "http://vault:8200"
}

auto_auth {
  method "approle" {
    mount_path = "auth/approle"
    config = {
      role_id_file_path   = "/vault/agent/approle/role-id"
      secret_id_file_path = "/vault/agent/approle/secret-id"
      # Keep the file: the agent re-authenticates after a restart and when the token reaches token_max_ttl (24h)
      remove_secret_id_file_after_reading = false
    }
  }
}

template_config {
  # KV secrets have no lease: re-read them every 5 minutes and rewrite the file if the value changed
  static_secret_render_interval = "5m"
  # If a secret can no longer be read (policy removed, path deleted...), exit instead of keeping stale files
  exit_on_retry_failure = true
}

# --- postgres: superuser (POSTGRES_USER_FILE / POSTGRES_PASSWORD_FILE) ---------------------------

template {
  contents             = "{{ with secret \"secret/data/infra/careermanager/postgres\" }}{{ .Data.data.username }}{{ end }}"
  destination          = "/vault/secrets/postgres/superuser-name"
  perms                = "0444" # postgres reads it as uid 999, the agent writes it as another user
  error_on_missing_key = true
}

template {
  contents             = "{{ with secret \"secret/data/infra/careermanager/postgres\" }}{{ .Data.data.password }}{{ end }}"
  destination          = "/vault/secrets/postgres/superuser-password"
  perms                = "0444"
  error_on_missing_key = true
}

# --- postgres: application user (read by docker/postgres/init/01-create-app-user.sh) ------------

template {
  contents             = "{{ with secret \"secret/data/careermanager/database\" }}{{ .Data.data.username }}{{ end }}"
  destination          = "/vault/secrets/postgres/app-user-name"
  perms                = "0444"
  error_on_missing_key = true
}

template {
  contents             = "{{ with secret \"secret/data/careermanager/database\" }}{{ .Data.data.password }}{{ end }}"
  destination          = "/vault/secrets/postgres/app-user-password"
  perms                = "0444"
  error_on_missing_key = true
}

# --- pgadmin: login (PGADMIN_DEFAULT_EMAIL / PGADMIN_DEFAULT_PASSWORD_FILE) ----------------------

template {
  contents             = "{{ with secret \"secret/data/infra/careermanager/pgadmin\" }}{{ .Data.data.email }}{{ end }}"
  destination          = "/vault/secrets/pgadmin/email"
  perms                = "0444" # pgadmin reads it as uid 5050
  error_on_missing_key = true
}

template {
  contents             = "{{ with secret \"secret/data/infra/careermanager/pgadmin\" }}{{ .Data.data.password }}{{ end }}"
  destination          = "/vault/secrets/pgadmin/password"
  perms                = "0444"
  error_on_missing_key = true
}

# --- pgadmin: pre-registered server (PGADMIN_SERVER_JSON_FILE) -----------------------------------

template {
  source               = "/vault/agent/templates/pgadmin-servers.json.ctmpl"
  destination          = "/vault/secrets/pgadmin/servers.json"
  perms                = "0444"
  error_on_missing_key = true
}
