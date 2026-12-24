# Deuda técnica: entrega segura del *secret zero* (AppRole del Vault Agent y de la app)

| Campo | Valor |
|---|---|
| Área | Entorno local · Vault |
| Tipo | Seguridad (credenciales de arranque) |
| Prioridad | Baja (en local, la máquina es de confianza; en un entorno real pasa a Alta) |
| Registrada | 2026-12-22 |

## Situación actual

Para leer secretos de Vault hay que autenticarse antes, y esa primera credencial (el *secret zero*) no puede venir de Vault:

- **Vault Agent** (plan `docs/plans/postgres-infra.md`): entra con el AppRole `infra-agent` (política `careermanager-infra-agent`).
  - El `role-id` y el `secret-id` están en ficheros de `docker/vault/agent/approle/`, ignorados en git y montados en el agente.
  - Lleva `remove_secret_id_file_after_reading = false` para poder volver a autenticarse tras un reinicio.
  - **Ya endurecido** (mejora 1, aplicada el 2026-12-22): ver la sección "Hecho".
- **Aplicación**: entra con el AppRole `careermanager` (política `app`) usando las variables `VAULT_ROLE_ID` y `VAULT_SECRET_ID` de la sesión (`docs/vault-configuracion.md` §6–7).
  - Su `secret-id` es de larga duración (hasta 720 h), de usos ilimitados y **sin restricción de origen**: quien lo obtenga puede autenticarse como la app desde cualquier sitio y durante semanas.
- El `secret-id` del agente sigue guardado en disco: quien lea el fichero puede usarlo desde la red `secrets-network` hasta que caduque.
- **La rotación es manual y solo local**: `make -C docker/vault secret-id-renew` escribe el `secret-id` en la carpeta que monta el agente. Fuera de esta máquina no sirve: ahí la entrega la resuelven el response wrapping o la identidad de plataforma (ver "Mejora propuesta").

## Hecho

**Mejora 1 aplicada al AppRole `infra-agent`** (2026-12-22, paso A2 de `docs/plans/postgres-infra.md`):

| Parámetro | Valor | Efecto |
|---|---|---|
| `secret_id_bound_cidrs` | `172.30.0.0/24` | El `secret-id` solo sirve desde la red `secrets-network` |
| `token_bound_cidrs` | `172.30.0.0/24` | El token del agente solo se acepta desde esa red |
| `secret_id_ttl` | `168h` | El `secret-id` caduca a la semana y hay que regenerarlo (guía: `docs/vault-agent-secret-id.md`, paso 7b) |
| `token_ttl` / `token_max_ttl` | `1h` / `24h` | El agente renueva su token cada hora y vuelve a autenticarse como máximo cada 24 h |

- La subred está fijada en `compose.yaml` (`ipam`, paso A1b) para que la restricción no se rompa al recrear la red.
- Comprobado: el login con el `secret-id` falla desde `127.0.0.1` (`source address unauthorized`) y funciona desde la IP del contenedor en `172.30.0.0/24`.

**Pendiente**: aplicar lo mismo al AppRole `careermanager` de la app (paso 4 del esbozo). Para la app no basta con copiar la restricción de IP: corre en el host y llega a Vault por el puerto publicado, así que la IP de origen que ve Vault es la del gateway de Docker y no es fija.

## Mejora propuesta

Que ningún `secret-id` de larga duración quede en disco ni en variables:

1. **Response wrapping**: un proceso de confianza (el orquestador o el pipeline de CI) pide a Vault un `secret-id` envuelto en un *wrapping token* de un solo uso y TTL corto (p. ej. 5 min). El agente lo desenvuelve al arrancar. Si alguien lo intercepta y lo usa antes, el desenvolvimiento legítimo falla y el robo queda al descubierto.
2. **Restricciones del AppRole**: `secret_id_ttl` corto, `secret_id_bound_cidrs` y `token_bound_cidrs` limitados a la subred de Docker o del entorno, y `token_ttl`/`token_max_ttl` ajustados.
3. **En infraestructura real, identidad de plataforma en lugar de AppRole**: métodos de autenticación `kubernetes`, AWS, GCP o Azure. La identidad la aporta la plataforma y desaparece el *secret zero*.

## Cuándo abordarla

Cualquiera de estas señales:

- Desplegar fuera de la máquina local (servidor compartido, nube, Kubernetes).
- Un pipeline de CI/CD necesita arrancar el agente o la app contra un Vault real.
- Más personas tienen acceso a la máquina o al repositorio.

## Esbozo de implementación

1. ~~**Endurecimiento inmediato en local**~~: **hecho** para `infra-agent` (ver "Hecho"). Pendiente para el AppRole `careermanager` de la app.
2. **Activar la auditoría** para ver autenticaciones y desenvolvimientos fallidos: `vault audit enable file file_path=/vault/logs/audit.log`, con un volumen para `/vault/logs`.
3. **Response wrapping** en el entorno real:
   - El orquestador o el CI ejecuta `vault write -wrap-ttl=5m -f auth/approle/role/infra-agent/secret-id` y deja el *wrapping token* en el fichero que lee el agente.
   - En `agent.hcl`: `secret_id_response_wrapping_path = "auth/approle/role/infra-agent/secret-id"` y `remove_secret_id_file_after_reading = true`.
4. Aplicar lo mismo a la app: entregar su `secret-id` envuelto, o que la app obtenga el token a través del propio Vault Agent (`auto_auth` con un *sink* o `api_proxy`).
5. **A largo plazo**: sustituir AppRole por el método de autenticación de la plataforma en la que se despliegue.

## Riesgos y precauciones

- **Reinicios**: con `secret-id` de un solo uso o borrado tras leerlo, un agente reiniciado no puede volver a autenticarse si su token ha caducado. Hace falta un mecanismo que entregue un nuevo *wrapping token* en cada arranque.
- **TTL de wrapping demasiado corto**: si el arranque tarda más que el `wrap-ttl`, el token caduca y el agente no arranca.
- **CIDR mal calculado**: con `bound_cidrs` erróneos el agente queda bloqueado. Comprobarlo con `docker network inspect secrets-network`.
- Aumenta la complejidad operativa: documentar el procedimiento de regeneración.

## Criterio de terminado

- Ningún `secret-id` de larga duración queda en disco ni en variables de entorno persistentes.
- El agente (y la app) obtienen su `secret-id` por response wrapping o usan un método de identidad de plataforma.
- El AppRole tiene `bound_cidrs` y TTLs cortos, y la auditoría de Vault está activa.
