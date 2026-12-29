# Deuda técnica: LLM as a judge para controlar lo que publica la IA

| Campo | Valor |
|---|---|
| Área | IA · Publicaciones |
| Tipo | Seguridad, calidad |
| Prioridad | Media (sube a Alta cuando un agente publique sin supervisión) |
| Registrada | 2026-12-28 |

## Situación actual

La IA no podrá borrar publicaciones: el borrado no se expone por MCP. Lo que publique o edite solo se valida con las reglas del dominio (longitud, formato), que no juzgan el contenido.

## Mejora propuesta

Un segundo modelo evalúa el texto antes de publicarlo: tono, datos inventados, información privada y coherencia con el perfil.

## Cuándo abordarla

Al integrar el agente (`ia-agente-con-tools-linkedin.md`) o antes, si las publicaciones pedidas por MCP dan problemas de contenido.

## Esbozo de implementación

- Puerto `PostReviewer` en `application/port`, que devuelve un veredicto con motivos.
- Adaptador en `infrastructure/gateway/ai`, con salida estructurada.
- El caso de uso decide qué hacer con el veredicto; el juez no publica ni bloquea por sí mismo.
- Conjunto de ejemplos revisados a mano para medir sus aciertos antes de confiar en él.

## Riesgos y precauciones

- El juez también es un LLM: se equivoca y el texto evaluado puede intentar manipularlo. Complementa las reglas en código y la aprobación humana, no las sustituye.
- Añade coste y latencia a cada publicación.
- Decidir qué pasa si el juez no responde; por defecto, no publicar.

## Criterio de terminado

Ninguna publicación pedida por la IA llega a LinkedIn sin veredicto, y hay tests para aprobado, rechazado y juez no disponible.
