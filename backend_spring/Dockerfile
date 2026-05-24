# Використовуємо Eclipse Temurin для збірки проекту (замість старого maven:openjdk)
FROM maven:3.9.6-eclipse-temurin-17 AS build
WORKDIR /app
COPY . .
# Збираємо проект, пропускаючи тести для прискорення
RUN mvn clean package -DskipTests

# Використовуємо ультралегкий JRE від Temurin (на базі Alpine) для фінального запуску
FROM eclipse-temurin:17-jre-alpine
WORKDIR /app
# Копіюємо зібраний jar файл з попереднього етапу
COPY --from=build /app/target/*.jar app.jar
ENTRYPOINT ["java", "-jar", "app.jar"]