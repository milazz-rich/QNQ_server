FROM litespeedtech/openlitespeed:latest

# Config del server (H2 + H3/QUIC dalla stessa istanza) e del virtual host.
COPY config/openlitespeed/httpd_config.conf /usr/local/lsws/conf/httpd_config.conf
COPY config/openlitespeed/vhconf.conf        /usr/local/lsws/conf/vhosts/localhost/vhconf.conf

# Cartella scrivibile per i log del vhost. benchmark/ e content/ e certs/
# arrivano come volumi read-only montati sotto /srv e /certs (vedi docker-compose.yml).
RUN mkdir -p /var/www/vhosts/localhost/logs

# L'ENTRYPOINT (/entrypoint.sh) e' quello dell'immagine base: nessun wrapper,
# il certificato self-signed viene letto direttamente da /certs.
