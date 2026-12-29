# Deuda técnica: credenciales dinámicas de PostgreSQL con Vault

| Campo | Valor |
|---|---|
| Área | Base de datos · Vault |
| Tipo | Seguridad (rotación de credenciales) |
| Prioridad | Baja (en local, el usuario fijo con la contraseña en Vault ya cumple el mínimo privilegio) |
| Registrada | 2026-12-22 |

## Situación actual

La aplicación se conecta a PostgreSQL con un usuario **estático**, `careermanager_app` (plan `docs/plans/postgres-infra.md`):

- El usuario lo crea `docker/postgres/init/01-create-app-user.sh` en el primer arranque del volumen.
- Su contraseña vive en Vault (`secret/careermanager/database`) y Spring Cloud Vault la inyecta como `spring.datasource.*`.
- La contraseña no caduca. Rotarla es manual: `ALTER ROLE` en Postgres y actualizar el secreto en Vault, en ese orden y sin cortes.
- Todas las instancias de la app comparten el mismo usuario, así que en los logs de Postgres no se distingue cuál hizo cada cosa.

## Mejora propuesta

Usar el **motor `database` de Vault** para generar **credenciales dinámicas**:

- Cada vez que la app arranca, Vault crea en Postgres un usuario temporal (`v-approle-careerma-…`) con una contraseña aleatoria y un TTL.
- Spring Cloud Vault pide esas credenciales al arrancar, renueva el *lease* y Vault borra el usuario cuando caduca.
- La contraseña nunca la ve una persona ni se guarda en el KV. Si se filtra, deja de servir al caducar el TTL.
- Cada instancia tiene su propio usuario, así que queda auditable.

## Cuándo abordarla

Cualquiera de estas señales:

- Desplegar en un entorno real (no local) o con varias instancias de la app.
- Aparece una política de rotación de contraseñas o un requisito de auditoría.
- Sospecha de que la contraseña estática se ha filtrado.

## Esbozo de implementación

1. **Rol propietario sin login**: `careermanager_owner NOLOGIN`, dueño de la BD y del esquema. Los usuarios dinámicos son miembros de ese rol.
2. **Usuario para Vault**: `vault_admin` con `CREATEROLE`. Su contraseña se rota después con `vault write -f database/rotate-root/careermanager`, y a partir de ahí solo la conoce Vault.
3. **Red**: el contenedor `vault` tiene que llegar a `postgres` (unirlo a `database-network`).
4. **Configurar el motor** (los comandos los ejecuta el usuario):
   ```sh
   vault secrets enable database
   vault write database/config/careermanager \
       plugin_name=postgresql-database-plugin \
       connection_url="postgresql://{{username}}:{{password}}@postgres:5432/careermanager" \
       allowed_roles="careermanager-app" \
       username="vault_admin" password="<contraseña inicial>"
   vault write database/roles/careermanager-app \
       db_name=careermanager \
       creation_statements="CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}' IN ROLE careermanager_owner;" \
       default_ttl=1h max_ttl=24h
   ```
5. **Política** `careermanager-app`: añadir `path "database/creds/careermanager-app" { capabilities = ["read"] }`.
6. **App**: `spring.cloud.vault.database.enabled: true`, `role: careermanager-app` y `backend: database`. Quitar `secret/careermanager/database` del `spring.config.import`.
7. **Flyway**: `spring.flyway.init-sqls: SET ROLE careermanager_owner`, para que las tablas sean del rol propietario y no del usuario temporal.
8. Retirar el usuario estático `careermanager_app` y su secreto KV.

## Riesgos y precauciones

- **Propiedad de los objetos**: si Flyway crea las tablas con el usuario temporal, quedan a su nombre y dan problemas cuando Vault lo borra. Por eso hacen falta el rol `careermanager_owner` y el `SET ROLE` (pasos 1 y 7).
- **Rotación al llegar a `max_ttl`**: el *lease* no se renueva más allá de `max_ttl`. Al caducar, Spring Cloud Vault obtiene credenciales nuevas, pero el pool de Hikari ya creado no las usa solo. Hay que reaccionar a los eventos de *lease* (`SecretLeaseContainer`) o elegir un `max_ttl` mayor que la vida de la instancia.
- **Dependencia de Vault en el arranque**: si Vault está sellado o caído, la app no puede conectarse a la BD. Esto ya pasa hoy con `vault://` sin `optional:`, pero aquí afecta también a la BD.
- **Tests**: siguen sin usar Vault real. Los `*IT` usan Postgres con credenciales ficticias (regla de `CLAUDE.md`).

## Criterio de terminado

- La app arranca con un usuario dinámico (`SELECT current_user` devuelve `v-…`) y Vault lo borra al caducar el *lease*.
- Las tablas creadas por Flyway pertenecen a `careermanager_owner`.
- El KV ya no contiene ninguna contraseña de base de datos de la app.
- Pasa una prueba de rotación al llegar a `max_ttl` sin errores de conexión.
