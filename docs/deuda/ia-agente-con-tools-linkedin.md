# Deuda técnica: agente de IA propio que use las tools de LinkedIn

| Campo | Valor |
|---|---|
| Área | IA · MCP |
| Tipo | Funcionalidad pendiente |
| Prioridad | Media (es el objetivo del proyecto, pero depende del servidor MCP) |
| Registrada | 2026-12-28 |

## Situación actual

LinkedIn no ofrece un servidor MCP. El primer paso es uno propio en `infrastructure/delivery/mcp`, usado por clientes externos. No hay agente. El `pom.xml` ya trae los starters de Ollama y del cliente MCP, que todavía no se usan.

## Mejora propuesta

Un agente propio que use esas tools para gestionar el perfil y las publicaciones.

## Cuándo abordarla

Cuando el servidor MCP funcione de principio a fin con un cliente externo.

## Esbozo de implementación

Decidir primero dónde vive el agente:

- **Aplicación aparte**, conectada por MCP: separación real y más aprendizaje, a cambio de otro despliegue.
- **Dentro de esta aplicación**, llamando a las tools directamente. Según una fuente consultada, conectarse por HTTP a su propio servidor MCP falla al arrancar.

Después: `@Tool` o `@McpTool` (la segunda no la ve el `ChatClient` directamente), y quién controla el bucle: `ToolCallingAdvisor` de Spring AI o un caso de uso propio.

## Riesgos y precauciones

- El bucle necesita límites de iteraciones, tiempo y coste.
- El borrado sigue prohibido para la IA.
- Valorar `ia-llm-as-a-judge.md` antes de permitirle publicar sin supervisión.

## Criterio de terminado

El agente completa un caso real (redactar y publicar) usando solo las tools permitidas, con tests guionizados en WireMock.
