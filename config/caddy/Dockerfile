FROM caddy:2-alpine

# H2 + H3 dalla stessa istanza (vedi Caddyfile). benchmark/, content/ e certs/
# arrivano come volumi read-only (vedi docker-compose.yml).
COPY config/caddy/Caddyfile /etc/caddy/Caddyfile

# La CMD dell'immagine base avvia gia': caddy run --config /etc/caddy/Caddyfile
