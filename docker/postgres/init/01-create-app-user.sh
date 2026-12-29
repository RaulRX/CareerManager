#!/usr/bin/env bash
# Creates the application role and its database, so that the application never uses the superuser.
# The postgres image runs it only once: on the first start, with an empty data volume.
#
# Settings: APP_DB_USER and APP_DB_PASSWORD, or their _FILE variants with the path of a file holding the value
# (production: files rendered by Vault Agent; tests: plain variables with fake credentials).

# Same options as the image entrypoint, which sources this file when it is not executable
set -Eeo pipefail

# Prints the value of the variable $1, or the content of the file given in $1_FILE
read_setting() {
  local name="$1" file_name="$1_FILE" value
  if [ -n "${!name:-}" ] && [ -n "${!file_name:-}" ]; then
    echo "ERROR: $name and $file_name are both set: use only one" >&2
    return 1
  fi
  value="${!name:-}"
  if [ -n "${!file_name:-}" ]; then
    value="$(cat "${!file_name}")" || return 1
  fi
  if [ -z "$value" ]; then
    echo "ERROR: $name (or $file_name) is required and must not be empty" >&2
    return 1
  fi
  printf '%s' "$value"
}

app_user="$(read_setting APP_DB_USER)"
app_password="$(read_setting APP_DB_PASSWORD)"

# \getenv + :"identifier" / :'literal': psql quotes the values, and the password is not in the process arguments
APP_USER_VALUE="$app_user" APP_PASSWORD_VALUE="$app_password" \
  psql -v ON_ERROR_STOP=1 --no-psqlrc --no-password --username "$POSTGRES_USER" --dbname postgres <<'SQL'
\getenv app_user APP_USER_VALUE
\getenv app_password APP_PASSWORD_VALUE

-- If a statement fails, do not write it (with the password) to the server log
SET log_min_error_statement = 'panic';

CREATE ROLE :"app_user" WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'app_password';
CREATE DATABASE careermanager OWNER :"app_user";

-- By default any role can connect to any database
REVOKE ALL ON DATABASE careermanager FROM PUBLIC;
SQL

echo "Role $app_user and database careermanager created"
