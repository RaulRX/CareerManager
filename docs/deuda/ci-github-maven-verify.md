# Deuda técnica: workflow de CI que ejecuta `mvn verify` en GitHub Actions

| Campo | Valor |
|---|---|
| Área | CI/CD · GitHub Actions |
| Tipo | Calidad (integración continua) |
| Prioridad | Media (aporta en cuanto haya tests reales; hoy solo existe la estructura) |
| Registrada | 2026-12-22 |

## Situación actual

- En `.github/workflows/` solo hay dos workflows (`enforce-develop-source-branch.yml` y `enforce-main-source-branch.yml`). Validan la rama de origen de los PR, pero **no compilan ni ejecutan tests**.
- Los tests (`*Test`, `*IT`, `*AT`), el check de JaCoCo y el de PIT solo se ejecutan en local, si alguien se acuerda.
- El plan `docs/plans/postgres-infra.md` deja `src/test/resources/docker/compose-test.yaml` preparado para que los tests levanten `postgres-dev` con Testcontainers (`ComposeContainer`), tanto en local como en CI.

## Mejora propuesta

Un workflow `ci.yml` que, en cada PR hacia `develop` y `main` (y en cada push a esas ramas), ejecute `mvn -B verify`. Eso cubre unitarios, arquitectura, IT, AT y el umbral de cobertura. El workflow se marca como *check* obligatorio en la protección de ramas.

Los runners `ubuntu-latest` traen Docker y `docker compose` v2, así que Testcontainers funciona sin servicios extra en el workflow.

## Cuándo abordarla

Cualquiera de estas señales:

- Exista el primer `*IT` real (`PostgresConnectionIT`, paso 22 del plan de Postgres).
- Se fusione código en `develop` que no se haya probado en local.
- Se incorpore más gente al proyecto.

## Esbozo de implementación

1. `.github/workflows/ci.yml`:
   - Disparadores: `pull_request` (ramas `develop` y `main`) y `push` (las mismas).
   - `permissions: contents: read` (mínimo privilegio, como los workflows actuales).
   - Pasos:
     - `actions/checkout`;
     - `actions/setup-java` con `distribution: temurin`, `java-version: 25` y `cache: maven`;
     - `mvn -B verify`;
     - `actions/upload-artifact` con `target/surefire-reports`, `target/failsafe-reports` y `target/site/jacoco` (con `if: always()`, para ver los informes aunque falle).
   - `timeout-minutes` explícito (p. ej. 20).
2. Job opcional de PIT (`mvn -B test -Pmutation`) con `workflow_dispatch` o `schedule` nocturno, para no alargar cada PR.
3. Protección de ramas en GitHub: exigir el check `ci` antes de fusionar en `develop` y `main`.
4. Más adelante: análisis de SonarQube con los informes que el `pom.xml` ya genera (`sonar.coverage.jacoco.xmlReportPaths` y `sonar.junit.reportPaths`).

## Riesgos y precauciones

- **Repositorio local de Maven**: `.mvn/maven.config` fija `-Dmaven.repo.local=.m2/repository`, pero `.mvn` está en el `.gitignore` y no llega al runner. En CI se usa `~/.m2`, que es la ruta que cachea `setup-java`. Si algún día se versiona `.mvn`, habrá que ajustar la caché.
- **No hay Maven Wrapper** (`mvnw`): se usa el Maven preinstalado del runner, cuya versión puede cambiar. Valorar añadir el wrapper para fijarla.
- **Tiempo y rate limits de Docker Hub**: cada ejecución descarga las imágenes (`postgres`, `testcontainers/ryuk`…). Las descargas anónimas tienen límite. Si aparecen errores `429`, hacer `docker login` con un token guardado en los secretos del repositorio.
- **Sin secretos reales**: los tests no usan Vault ni credenciales reales (regla de `CLAUDE.md`). El workflow no debe necesitar ningún secreto para pasar.
- **`withLocalCompose(true)`** depende del `docker compose` del runner. Si cambia de versión mayor, revisar la compatibilidad con Testcontainers.

## Criterio de terminado

- Cada PR a `develop` o `main` ejecuta `mvn -B verify` y el resultado aparece como check.
- El check es obligatorio en la protección de ramas.
- Los informes de tests y cobertura se descargan como artefactos.
- El workflow no requiere secretos para pasar.
