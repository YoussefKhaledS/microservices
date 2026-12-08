# Start with a base image containing the Java runtime (Java 25, matching <java.version> in pom.xml)
FROM eclipse-temurin:25-jre

# MAINTAINER is deprecated, LABEL is the replacement
LABEL org.opencontainers.image.authors="ykhaled"

# Copy the application's fat jar (built by "mvn clean install") into the image
COPY target/accounts-0.0.1-SNAPSHOT.jar accounts-0.0.1-SNAPSHOT.jar

# Port the app listens on inside the container (server.port in application.yml)
EXPOSE 8081

# Command that runs when the container starts
ENTRYPOINT ["java", "-jar", "accounts-0.0.1-SNAPSHOT.jar"]
