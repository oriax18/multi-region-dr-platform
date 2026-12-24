# Stage 1: Build JAR via Maven (matches Jenkins mvn flow)
FROM maven:3.9-eclipse-temurin-21-alpine AS builder
WORKDIR /workspace
COPY pom.xml .
COPY src ./src
RUN mvn -B -DskipTests package

# Stage 2: Minimal runtime image with non-root user
FROM eclipse-temurin:21-jre-alpine AS runtime
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
WORKDIR /app
COPY --from=builder /workspace/target/orders-api-1.0.0-SNAPSHOT.jar /app/app.jar
ENV PORT=8080 AWS_REGION=us-east-1 APP_VERSION=dev
EXPOSE 8080
USER appuser
ENTRYPOINT ["java", "-jar", "/app/app.jar"]