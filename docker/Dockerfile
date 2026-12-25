FROM eclipse-temurin:25-jdk-jammy AS builder

WORKDIR /app
COPY pom.xml mvnw ./
COPY .mvn/ .mvn/
RUN ./mvnw -B -ntp dependency:go-offline

COPY src/ src/
RUN ./mvnw -B -ntp clean package

FROM eclipse-temurin:25-jdk-jammy

WORKDIR /app
COPY --from=builder /app/ /app/
COPY --from=builder /root/.m2/ /root/.m2/

ENTRYPOINT ["./mvnw", "gatling:test"]
