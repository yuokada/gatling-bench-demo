FROM eclipse-temurin:17-jdk-jammy AS builder

WORKDIR /app
COPY pom.xml mvnw ./
COPY .mvn/ .mvn/
RUN ./mvnw -B -ntp dependency:go-offline

COPY src/ src/
RUN ./mvnw -B -ntp clean package

FROM eclipse-temurin:17-jdk-jammy AS awscli

ARG AWS_CLI_VERSION=2.44.8
WORKDIR /tmp/aws-cli-install
RUN set -eu; \
    case "$(dpkg --print-architecture)" in \
        amd64) aws_arch=x86_64 ;; \
        arm64) aws_arch=aarch64 ;; \
        *) echo 'Unsupported architecture for AWS CLI' >&2; exit 1 ;; \
    esac; \
    apt-get update; \
    apt-get install --no-install-recommends -y curl unzip; \
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}-${AWS_CLI_VERSION}.zip" -o awscliv2.zip; \
    unzip -q awscliv2.zip; \
    ./aws/install; \
    rm -rf /var/lib/apt/lists/* awscliv2.zip aws

FROM eclipse-temurin:17-jdk-jammy

WORKDIR /app
COPY --from=builder /app/ /app/
COPY --from=builder /root/.m2/ /root/.m2/
COPY --from=awscli /usr/local/aws-cli/ /usr/local/aws-cli/
ENV PATH="/usr/local/aws-cli/v2/current/bin:${PATH}"
COPY ecs/bin/run-gatling.sh ./run-gatling.sh

ENTRYPOINT ["/app/run-gatling.sh"]
