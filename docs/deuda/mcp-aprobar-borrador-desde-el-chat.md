# Deuda técnica: aprobar borradores sin salir del chat (MCP elicitation)

| Campo | Valor |
|---|---|
| Área | IA · MCP |
| Tipo | Mejora de uso |
| Prioridad | Baja (la aprobación por REST ya da la garantía) |
| Registrada | 2026-12-28 |

## Situación actual

La IA crea el borrador por MCP, pero el usuario lo aprueba por REST, fuera del chat.

## Mejora propuesta

Usar *elicitation* de MCP: el servidor pide la confirmación al usuario a través del cliente, sin que el modelo rellene la respuesta.

## Cuándo abordarla

Cuando el flujo con aprobación por REST funcione y salir del chat resulte molesto.

## Esbozo de implementación

- La petición se hace desde `infrastructure/delivery/mcp` y llama al mismo caso de uso de aprobación.
- Ajustar la regla de `ArchitectureTest` que impide a `delivery/mcp` usar casos de uso `Approve*`.

## Riesgos y precauciones

- No todos los clientes MCP lo admiten: mantener REST como alternativa.
- La garantía pasa a depender de que el cliente pregunte de verdad al usuario.

## Criterio de terminado

Se puede aprobar o rechazar un borrador desde el chat, y un cliente sin elicitation sigue funcionando con REST.
