FROM macbre/nginx-http3:latest

# nginx community con supporto HTTP/3 reale (--with-http_v3_module).
# Server block: H2 (TCP) + H3/QUIC (UDP) dalla stessa istanza.
# benchmark/, content/ e certs/ arrivano come volumi read-only (vedi
# docker-compose.yml). Il nostro file sostituisce l'unico server di default.
COPY config/nginx/nginx.conf /etc/nginx/conf.d/default.conf

# La CMD dell'immagine base avvia gia': nginx -g "daemon off;"
