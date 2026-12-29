package es.ai.project.careermanager.config;

import java.io.File;
import java.time.Duration;

import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.containers.ComposeContainer;
import org.testcontainers.containers.wait.strategy.Wait;

/**
 * Base class for the tests that need the containers of compose-test.yaml.
 * They start once per JVM and are shared by every subclass.
 */
@ActiveProfiles("test")
public abstract class ComposeEnvironment {

    // Path from the project root, not from the classpath: the compose file mounts the init scripts with a relative path
    private static final File COMPOSE_FILE = new File("src/test/resources/docker/compose-test.yaml");

    private static final String POSTGRES_SERVICE = "postgres-dev";
    private static final int POSTGRES_PORT = 5432;

    // Without a Docker image in the constructor, Testcontainers uses the local "docker compose"
    private static final ComposeContainer ENVIRONMENT = new ComposeContainer(COMPOSE_FILE)
            .withServices(POSTGRES_SERVICE)
            .withExposedService(POSTGRES_SERVICE, POSTGRES_PORT,
                    Wait.forHealthcheck().withStartupTimeout(Duration.ofSeconds(90)));

    static {
        // Never stopped here: Ryuk removes the containers when the JVM ends
        ENVIRONMENT.start();
    }

    // Used by spring.datasource.url in application-test.yaml
    @DynamicPropertySource
    static void postgresAddress(DynamicPropertyRegistry registry) {
        registry.add("test.postgres.host", () -> ENVIRONMENT.getServiceHost(POSTGRES_SERVICE, POSTGRES_PORT));
        registry.add("test.postgres.port", () -> ENVIRONMENT.getServicePort(POSTGRES_SERVICE, POSTGRES_PORT));
    }
}