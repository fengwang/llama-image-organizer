#FROM ghcr.io/cirruslabs/flutter:3.19.0 AS build
FROM ghcr.io/cirruslabs/flutter:3.35.5 AS build

WORKDIR /app
COPY frontend /app
RUN flutter create . --platforms=web --project-name image_organizer_frontend
RUN flutter config --no-analytics
RUN flutter pub get
# update the backend url if you are not running the backend on localhost
RUN flutter build web --release --dart-define=BACKEND_URL=http://127.0.0.1:8000

FROM nginx:alpine
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
