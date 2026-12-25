# The relay and the web server with the exported game in one image, for a place that runs a
# single container. docker-compose.yml does the same with two, and needs no image of its own.
# Export the game into export/web first (./deploy.sh does), then:
#   docker build -t paintball .
#   docker run -d --restart unless-stopped -p 127.0.0.1:8080:80 paintball
FROM node:24-alpine AS relay
WORKDIR /app
# Exactly what the lock file says, with no install scripts run.
COPY server/package.json server/package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts
COPY server/index.js ./

FROM nginx:alpine
# Copy relay server
COPY --from=relay /usr/local/bin/node /usr/local/bin/node
COPY --from=relay /app /opt/relay
# Copy game files
COPY export/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
# Startup script
COPY start.sh /start.sh
RUN chmod +x /start.sh
EXPOSE 80
CMD ["/start.sh"]
