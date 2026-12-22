# Deuda técnica: inicializar `vault-dev` con un script reproducible

| Campo | Valor |
|---|---|
| Área | Entorno local · Vault |
| Tipo | Mejora de experiencia de desarrollo / reproducibilidad |
| Prioridad | Baja (no bloquea nada hoy) |
| Registrada | 2026-12-22 |

## Situación actual

Para arrancar la aplicación en local se usa el servicio `vault` (modo server), configurado a mano siguiendo [`docs/vault-configuracion.md`](../vault-configuracion.md):

- Tras cada reinicio del contenedor hay que **desellar** Vault (3 unseal keys).
- Las políticas, usuarios, AppRole y secretos se crearon **a mano** con la CLI. Persisten en el volumen, pero no están en el código: si se borra el volumen (`docker compose down -v`) o llega alguien nuevo al equipo, hay que repetir toda la guía.

Es una decisión deliberada para la fase de aprendizaje: hacer el ciclo real (init, unseal, políticas) a mano es la mejor forma de entender Vault.

## Mejora propuesta

Usar `vault-dev` (modo dev: arranca desellado y en memoria) junto con un **script de inicialización** que, en cada arranque, cree:

- los motores de secretos (`secret/` kv-v2),
- las políticas (`admin`, `careermanager-dev`, `careermanager-app`),
- los métodos de autenticación (`userpass`, `approle`) y el rol `careermanager`,
- los secretos con **valores de desarrollo** (nunca valores reales).

Resultado: `docker compose --profile dev up -d` deja un Vault listo y siempre idéntico, sin pasos manuales.

## Cuándo abordarla

Cualquiera de estas señales:

- Desellar tras cada reinicio se vuelve una molestia diaria.
- Se incorpora más gente al equipo y hay que replicar el entorno.
- Se necesita recrear Vault con frecuencia (cambios de políticas, pruebas desde cero).
- El CI necesita un Vault local configurado (por ejemplo, para un entorno efímero de demo).

## Esbozo de implementación

1. **Políticas como ficheros** en el repo: `docker/vault/policies/*.hcl`. Pasan a revisarse en los PR como cualquier otro código.
2. **Script idempotente** `docker/vault/init/init.sh`: comprueba antes de crear (o ignora el error "already enabled"), para que relanzarlo no falle.
3. **Servicio de un solo uso** en `compose.yaml` (por ejemplo `vault-dev-init`): misma imagen, `depends_on: vault-dev` con `condition: service_healthy`, ejecuta el script contra `http://vault-dev:8200` por la red `secrets-network` y termina.
4. **Credenciales de AppRole fijas en local**: en modo dev se pueden fijar `role_id` y `secret_id` conocidos (`.../role-id` y `.../custom-secret-id`), así la app arranca siempre con los mismos valores locales sin copiarlos a mano.
5. **Actualizar** `application-local.yaml` (puerto 8201 o el que corresponda), `docs/vault-local.md`, `docs/vault-configuracion.md` y `CLAUDE.md`.

## Riesgos y precauciones

- **"En el código" significa configuración, no secretos.** Políticas, roles y estructura sí; valores reales de secretos, nunca. El script solo usa valores ficticios de desarrollo.
- **Se pierde la práctica del ciclo real** (init/unseal). Mantener el servicio `vault` (modo server) en el compose para quien quiera seguir usándolo.
- **Divergencia con producción**: si las políticas del script y las de producción se escriben por separado, pueden desalinearse. Lo ideal es que ambas salgan de los mismos ficheros `.hcl` (o, más adelante, de Terraform con el provider de Vault).

## Criterio de terminado

- `docker compose --profile dev up -d` deja Vault configurado sin intervención manual.
- Relanzar el script no falla (idempotente).
- La aplicación arranca en local contra `vault-dev` usando AppRole y la política `careermanager-app`, no el token `root`.
- Las políticas solo existen en `docker/vault/policies/` (una única fuente).
