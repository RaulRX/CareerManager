package es.ai.project.careermanager.infrastructure.repository;

import static org.assertj.core.api.Assertions.assertThat;

import es.ai.project.careermanager.config.ComposeEnvironment;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.jdbc.core.simple.JdbcClient;

/** Checks that the application reaches PostgreSQL with its own role, and that Flyway and Hibernate start. */
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
class PostgresConnectionIT extends ComposeEnvironment {

    @Autowired
    private JdbcClient jdbcClient;

    @Autowired
    private Flyway flyway;

    @Test
    void should_connect_as_application_user_when_context_starts() {
        String user = jdbcClient.sql("SELECT current_user").query(String.class).single();
        String database = jdbcClient.sql("SELECT current_database()").query(String.class).single();

        assertThat(user).isEqualTo("apptestuser");
        assertThat(database).isEqualTo("careermanager");
    }

    @Test
    void should_have_no_pending_migrations_when_context_starts() {
        assertThat(flyway.info().pending()).isEmpty();
    }
}