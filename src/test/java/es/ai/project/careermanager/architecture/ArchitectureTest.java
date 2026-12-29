package es.ai.project.careermanager.architecture;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;
import static com.tngtech.archunit.library.Architectures.layeredArchitecture;

import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.junit.AnalyzeClasses;
import com.tngtech.archunit.junit.ArchTest;
import com.tngtech.archunit.lang.ArchRule;

/** Rules of the clean-architecture skill. */
@AnalyzeClasses(packages = "es.ai.project.careermanager", importOptions = ImportOption.DoNotIncludeTests.class)
class ArchitectureTest {

    private static final String ROOT = "es.ai.project.careermanager";
    private static final String DOMAIN = ROOT + ".domain..";
    private static final String APPLICATION = ROOT + ".application..";
    private static final String INFRASTRUCTURE = ROOT + ".infrastructure..";
    private static final String DELIVERY = ROOT + ".infrastructure.delivery..";
    private static final String MCP = ROOT + ".infrastructure.delivery.mcp..";
    private static final String GATEWAY = ROOT + ".infrastructure.gateway..";
    private static final String REPOSITORY = ROOT + ".infrastructure.repository..";

    @ArchTest
    static final ArchRule dependencies_point_inwards = layeredArchitecture()
            .consideringOnlyDependenciesInLayers()
            .withOptionalLayers(true) // the layers are still empty
            .layer("Domain").definedBy(DOMAIN)
            .layer("Application").definedBy(APPLICATION)
            .layer("Infrastructure").definedBy(INFRASTRUCTURE)
            .whereLayer("Infrastructure").mayNotBeAccessedByAnyLayer()
            .whereLayer("Application").mayOnlyBeAccessedByLayers("Infrastructure");

    @ArchTest
    static final ArchRule domain_only_uses_java_and_lombok = classes()
            .that().resideInAPackage(DOMAIN)
            .should().onlyDependOnClassesThat().resideInAnyPackage(DOMAIN, "java..", "lombok..")
            .allowEmptyShould(true);

    // Spring is allowed as annotations, not as an API: anything else needs a port
    @ArchTest
    static final ArchRule application_does_not_use_technical_apis = classes()
            .that().resideInAPackage(APPLICATION)
            .should().onlyDependOnClassesThat().resideInAnyPackage(
                    APPLICATION, DOMAIN, "java..", "lombok..", "org.slf4j..",
                    "org.springframework.stereotype..",
                    "org.springframework.transaction.annotation..",
                    "org.springframework.validation.annotation..",
                    "jakarta.validation..")
            .allowEmptyShould(true);

    @ArchTest
    static final ArchRule delivery_only_calls_use_cases = noClasses()
            .that().resideInAPackage(DELIVERY)
            .should().dependOnClassesThat().resideInAnyPackage(GATEWAY, REPOSITORY)
            .allowEmptyShould(true);

    // The AI can neither delete posts nor approve its own drafts
    @ArchTest
    static final ArchRule mcp_cannot_delete_or_approve = noClasses()
            .that().resideInAPackage(MCP)
            .should().dependOnClassesThat().haveSimpleNameStartingWith("Delete")
            .orShould().dependOnClassesThat().haveSimpleNameStartingWith("Approve")
            .allowEmptyShould(true);

    // Runtime flow: delivery -> use case -> gateway/repository, never backwards
    @ArchTest
    static final ArchRule outbound_adapters_do_not_call_back = noClasses()
            .that().resideInAnyPackage(GATEWAY, REPOSITORY)
            .should().dependOnClassesThat().resideInAnyPackage(ROOT + ".application.usecase..", DELIVERY)
            .allowEmptyShould(true);
}