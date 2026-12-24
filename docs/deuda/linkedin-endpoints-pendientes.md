# Deuda técnica: endpoints de Share on LinkedIn pendientes (images, videos, reactions, documents BATCH_GET)

| Campo | Valor |
|---|---|
| Área | Integración LinkedIn · Publicaciones |
| Tipo | Funcionalidad pendiente |
| Prioridad | Media para imágenes (el formato más habitual en LinkedIn); Baja para el resto |
| Registrada | 2026-12-22 |

## Situación actual

La primera iteración del plan `docs/plans/linkedin-integration.md` cubre:
- `GET /v2/userinfo`;
- `POST /rest/posts` (texto, artículo y documento), `PARTIAL_UPDATE` y `DELETE` de posts;
- `POST /rest/documents?action=initializeUpload` + subida binaria y `GET /rest/documents/{id}`.

El portal de la app lista más endpoints con el scope `w_member_social` (Member, 3-legged) que se dejan para más adelante:

| Endpoint | Operaciones en el portal |
|---|---|
| `/rest/images` | `ACTION initializeUpload`, `BATCH_GET`, `GET /{imageId}`, `PARTIAL_UPDATE /{imageId}` |
| `/rest/videos` | `ACTION initializeUpload`, `ACTION finalizeUpload`, `BATCH_GET`, `GET /{videoId}`, `PARTIAL_UPDATE /{videoId}` |
| `/rest/reactions/{id}` | `FINDER entity`, `PARTIAL_UPDATE`, `DELETE` (el portal **no** lista CREATE) |
| `/rest/documents` | `BATCH_GET` |

`FINDER associatedAccount` de `/rest/documents` (y su equivalente en images y videos) **no aplica**: es la media library de cuentas publicitarias (`urn:li:sponsoredAccount`). No se registra como deuda.

## Mejora propuesta

1. **Posts con imagen**: `initializeUpload` → subida binaria a `uploadUrl` → esperar a `AVAILABLE` → `POST /rest/posts` con `content.media.id = urn:li:image:…` y `altText`.
2. **Posts con vídeo**:
   - `initializeUpload` con `fileSizeBytes`;
   - subida por partes de 4 MB con `PUT` a cada `uploadInstructions[].uploadUrl`, guardando el `ETag` de cada parte;
   - `finalizeUpload` con `uploadToken` y los `ETag` **en el mismo orden**;
   - esperar a `AVAILABLE` y crear el post.
   - Miniatura y subtítulos son opcionales.
3. **Reacciones**: listar las reacciones de un post (`FINDER entity`), cambiar el tipo de reacción (`PARTIAL_UPDATE`: LIKE, PRAISE, EMPATHY, INTEREST, APPRECIATION, ENTERTAINMENT) y borrarla (`DELETE`).
4. **`BATCH_GET` de documentos, imágenes y vídeos**: consultar el estado de varios recursos en una sola llamada (útil para publicaciones con varios medios o para un panel de estado).

## Cuándo abordarla

- Cuando la primera iteración (texto, artículo y documento) funcione de extremo a extremo.
- Cuando el agente o las tools MCP necesiten publicar imágenes o vídeo, o gestionar interacciones.

## Esbozo de implementación

1. **Dominio** (`publication/core/domain`): ampliar el `sealed` `PostContent` con `ImageFile` (JPG/GIF/PNG, < 36 152 320 píxeles, GIF hasta 250 fotogramas, `altText` ≤ 4086) y `VideoFile` (MP4, de 3 s a 30 min, con límites de tamaño a verificar). Cada uno con sus invariantes y `*Test`.
2. **Gateway**: generalizar el flujo de subida de documentos (inicializar → subir → esperar → publicar) en un componente común con una estrategia por tipo de medio. El vídeo añade la subida por partes y `finalizeUpload`.
3. **Streaming**: los vídeos (hasta cientos de MB) no se cargan enteros en memoria. Hay que leer y enviar por partes, de la petición entrante a LinkedIn.
4. **Reacciones**: capacidad nueva (p. ej. feature `engagement/`) con su puerto, casos de uso, gateway y controller, siguiendo la misma estructura que `publication/`.
5. **Tests**: `*IT` con WireMock para cada endpoint (éxito, 4xx/5xx, timeouts, payload inválido). Para el vídeo, escenarios con estado de WireMock que guionicen las partes, el `finalizeUpload` y el *polling* del estado.
6. **Delivery**: endpoints REST nuevos y, cuando exista el MCP, sus tools.

## Riesgos y precauciones

- **Contradicciones en la documentación**:
  - La doc de Images dice que un token con solo `w_member_social` no puede hacer `GET` de `/rest/images`, pero el portal lo lista. Verificarlo con una llamada real.
  - El tamaño máximo de vídeo aparece como 500 MB en un sitio y 5 GB en otro.
- **Reacciones sin CREATE**: el portal no lista la creación de reacciones. Sin ella solo se pueden consultar, cambiar o borrar las existentes. Confirmar antes de diseñar la funcionalidad.
- **`PARTIAL_UPDATE` de images y videos** solo modifica `mediaLibraryMetadata`, pensado para cuentas publicitarias. Probablemente no aporte nada para un miembro.
- **Versionado**: todas las llamadas usan la cabecera `LinkedIn-Version`. Revisar que la versión configurada sigue activa (la `202601` deja de funcionar el 15/01/2027).
- **Límite de 150 peticiones/día por miembro**: subir un vídeo por partes y hacer *polling* consume varias peticiones por publicación.
- **URLs de subida que caducan**: si la subida tarda más que `uploadUrlExpiresAt` / `uploadUrlsExpireAt`, falla con 401 y hay que reiniciar el flujo.

## Criterio de terminado

- Se pueden publicar posts con imagen y con vídeo desde la API REST (y desde MCP si ya existe), con sus `*IT` en WireMock.
- Las reacciones disponibles en el portal están implementadas o descartadas de forma justificada en esta ficha.
- `BATCH_GET` se usa donde aporta, o queda descartado de forma justificada.
- Las contradicciones de la documentación quedan resueltas y anotadas.
