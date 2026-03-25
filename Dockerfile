FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /workspace

COPY .mvn/settings-docker.xml /root/.m2/settings.xml
COPY pom.xml .

RUN --mount=type=cache,target=/root/.m2/repository mvn -B -DskipTests dependency:go-offline

COPY src ./src

RUN --mount=type=cache,target=/root/.m2/repository mvn -B -DskipTests clean package

FROM eclipse-temurin:17-jre
WORKDIR /app

LABEL org.opencontainers.image.source="https://github.com/nexy847/github-action-demo"

COPY --from=build /workspace/target/demo-0.0.1-SNAPSHOT.jar app.jar

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
