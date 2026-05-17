FROM litespeedtech/openlitespeed:latest

COPY site/ /var/www/vhosts/localhost/html/
COPY HTTP2/openlitespeed/vhconf.conf /usr/local/lsws/conf/vhosts/localhost/vhconf.conf
COPY HTTP2/openlitespeed/httpd_config.conf /usr/local/lsws/conf/httpd_config.conf

RUN mkdir -p /var/www/vhosts/localhost/logs \
    && printf '#!/bin/sh\nset -e\nLE_CERT="/etc/letsencrypt/live/milaz.it/fullchain.pem"\nLE_KEY="/etc/letsencrypt/live/milaz.it/privkey.pem"\nmkdir -p /certs/live\nif [ -f "$LE_CERT" ]; then\n  ln -sf "$LE_CERT" /certs/live/fullchain.pem\n  ln -sf "$LE_KEY"  /certs/live/privkey.pem\n  echo "[OLS entrypoint] Usando certificato Lets Encrypt"\nelse\n  ln -sf /certs/milaz.it.crt /certs/live/fullchain.pem\n  ln -sf /certs/milaz.it.key /certs/live/privkey.pem\n  echo "[OLS entrypoint] Usando self-signed come fallback"\nfi\nexec /entrypoint.sh\n' > /ols-entrypoint.sh \
    && chmod +x /ols-entrypoint.sh

ENTRYPOINT ["/ols-entrypoint.sh"]
