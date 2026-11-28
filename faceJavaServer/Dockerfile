FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /build
ARG MAVEN_CENTRAL_URL=https://repo.maven.apache.org/maven2

COPY faceJavaServer/pom.xml faceJavaServer/maven-settings.xml ./
COPY faceJavaServer/common/ ./common/
COPY faceJavaServer/face-service/pom.xml ./face-service/
COPY faceJavaServer/face-service/src/ ./face-service/src/
RUN --mount=type=cache,target=/root/.m2,sharing=locked \
    mvn -B -ntp -s maven-settings.xml -pl :face-service -am package -DskipTests

FROM eclipse-temurin:17-jre-jammy
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl libgl1 libglib2.0-0 libgomp1 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=build /build/face-service/target/face-service-*-exec.jar /app/face-service.jar
WORKDIR /state
EXPOSE 8081
ENTRYPOINT ["java", "-jar", "/app/face-service.jar"]
