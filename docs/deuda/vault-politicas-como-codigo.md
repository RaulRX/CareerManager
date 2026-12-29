# Deuda técnica: políticas y roles de Vault como código

| Campo | Valor |
|---|---|
| Área | Entorno local · Vault |
| Tipo | Mejora, reproducibilidad |
| Prioridad | Baja (no bloquea nada hoy) |
| Registrada | 2026-12-28 |

## Situación actual

Las políticas, los AppRole y los métodos de autenticación se crearon a mano. Solo existen en el volumen `careermanager-vault-data` y como texto en `docs/vault-configuracion.md`, que no se versiona. Con un `docker compose down -v` hay que repetir la guía entera.

## Mejora propuesta

Guardar las políticas en el repo (`docker/vault/policies/*.hcl`) y un script que las aplique junto con los roles. Los secretos no: esos se insertan siempre a mano.

## Cuándo abordarla

Al añadir la próxima política (`careermanager-oauth-tokens`, fase 4 de `linkedin-integration.md`), si hay que recrear Vault o si entra alguien al equipo.

## Esbozo de implementación

1. Exportar las políticas actuales a ficheros `.hcl` y revisarlas.
2. Script idempotente en `docker/vault/scripts/`, con su comando en el `Makefile`.
3. Enlazar los ficheros desde `docs/vault-configuracion.md`, en lugar de copiar su contenido.

## Riesgos y precauciones

- En el repo solo va configuración: nunca secretos, `role-id`, `secret-id` ni unseal keys.
- El script necesita una sesión con permisos de administración: la abre el usuario.
- Un cambio hecho a mano en Vault se perdería al relanzar el script.

## Criterio de terminado

Con un Vault recién inicializado y desellado, un solo comando deja creadas las políticas y los roles, y relanzarlo no falla.
