FROM node:24-alpine
WORKDIR /app
COPY package.json package-lock.json ./
# Exactly what the lock file says, with no install scripts run.
RUN npm ci --omit=dev --ignore-scripts
COPY index.js ./
EXPOSE 9090
# Not as root: the relay only needs to open a port above 1024 and reads nothing but its own code.
USER node
CMD ["node", "index.js"]
