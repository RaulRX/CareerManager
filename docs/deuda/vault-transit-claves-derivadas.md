# Deuda técnica: clave derivada de Vault Transit ligada a cada usuario (`derived=true` + `context`)

| Campo | Valor |
|---|---|
| Área | Seguridad · Vault Transit · Tokens OAuth |
| Tipo | Endurecimiento de seguridad |
| Prioridad | Baja (exige un atacante con escritura en la BD), pero **barata solo si se decide al crear la clave** |
| Registrada | 2026-12-22 |

## Situación actual

Es una situación prevista: todavía no está implementada. La fase 4 de `docs/plans/linkedin-integration.md` guarda los tokens OAuth de cada usuario en la tabla `oauth2_authorized_client` de PostgreSQL, cifrados con la clave Transit `careermanager-oauth-tokens`:

- La clave es **normal** (no derivada): cualquier texto cifrado `vault:v1:…` se descifra igual, esté en la fila que esté.
- **Riesgo**: alguien con escritura en la BD pero sin acceso a Vault puede copiar el `access_token_value` cifrado del usuario A en la fila del usuario B. Cuando la app cargue el token de B, Vault lo descifrará sin quejarse y la app actuará en LinkedIn **como A** en nombre de B (ataque de intercambio de textos cifrados).

## Mejora propuesta

Ligar cada texto cifrado a su fila:

- **Opción recomendada, clave derivada**: crear la clave con `derived=true`. Vault deriva una subclave distinta por cada `context` que se le pasa. Con `context = registrationId|principalName` (p. ej. `linkedin|<sub>`), un texto cifrado copiado a otra fila no se puede descifrar: el contexto no coincide y Vault devuelve error.
- **Alternativa a verificar, `associated_data` (AAD)**: con claves AEAD (`aes256-gcm96`), Transit admite datos asociados en `encrypt`/`decrypt`, con el mismo efecto y sin derivar claves. Comprobar el soporte en la versión de Vault (2.2) y en Spring Vault antes de elegirla.

En los dos casos, un descifrado fallido se trata como "no hay token": se borra la fila, se pide un nuevo login y se registra un aviso de seguridad.

## Cuándo abordarla

- **Lo ideal: al implementar la fase 4 del plan de LinkedIn** (paso 14, creación de la clave Transit). `derived` solo se puede fijar al **crear** la clave. Más tarde obliga a crear otra clave y migrar todos los tokens.
- Si no se hizo entonces: cuando se audite la seguridad del almacenamiento de tokens o crezca el número de usuarios o de personas con acceso a la BD.

## Esbozo de implementación

1. Crear la clave derivada (lo ejecuta el usuario):
   ```sh
   vault write transit/keys/careermanager-oauth-tokens type=aes256-gcm96 derived=true
   ```
   No activar `convergent_encryption`: haría que el mismo token cifrado dos veces diera el mismo texto cifrado, y eso revela cuándo dos valores son iguales.
2. `TransitTokenCipher`: `encrypt(plaintext, context)` y `decrypt(ciphertext, context)`. En Spring Vault, `VaultTransitContext.builder().context(bytes).build()` pasado a `opsForTransit().encrypt/decrypt`.
3. Mappers de `JdbcOAuth2AuthorizedClientService`: construir el `context` con las columnas `client_registration_id` y `principal_name` de la propia fila, codificado en UTF-8.
4. Gestión del error: si el descifrado falla, borrar la fila y lanzar la excepción de "autorización requerida" (nuevo login). Nunca registrar en los logs ni el texto cifrado ni el token.
5. `*IT` (Testcontainers Postgres + Vault): copiar el texto cifrado de una fila a otra y comprobar que la carga falla y no devuelve el token ajeno.
6. **Si la clave ya existía sin derivar**: crear `careermanager-oauth-tokens-v2` con `derived=true`, migrar con un script (descifrar con la vieja y cifrar con la nueva y su contexto), cambiar la propiedad `careermanager.oauth2.transit-key` y retirar la clave vieja.

## Riesgos y precauciones

- **Contexto estable**: si cambia el formato de `principalName` o de `registrationId`, ningún token antiguo se podrá descifrar y todos los usuarios tendrán que volver a hacer login. Documentar el formato del contexto como un contrato.
- **`derived` no se puede cambiar después**: decidirlo tarde significa migración (paso 6).
- **Rotación**: `transit/keys/…/rotate` y `rewrap` siguen funcionando, pero `rewrap` también necesita el `context`.
- **Política**: no cambia (`update` en `transit/encrypt/…` y `transit/decrypt/…`).

## Criterio de terminado

- La clave Transit de los tokens tiene `derived=true` (o se usa AAD verificada) y cada `encrypt`/`decrypt` lleva el contexto de su fila.
- Un `*IT` demuestra que un texto cifrado copiado a otra fila no se descifra.
- El formato del contexto está documentado.
