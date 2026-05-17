FROM nginx:1.27-alpine

COPY site/ /usr/share/nginx/html/
COPY HTTP2/nginx/nginx.conf /etc/nginx/conf.d/default.conf

RUN printf '#!/bin/sh\nset -e\nLE_CERT="/etc/letsencrypt/live/milaz.it/fullchain.pem"\nLE_KEY="/etc/letsencrypt/live/milaz.it/privkey.pem"\nmkdir -p /certs/live\nif [ -f "$LE_CERT" ]; then\n  ln -sf "$LE_CERT" /certs/live/fullchain.pem\n  ln -sf "$LE_KEY"  /certs/live/privkey.pem\n  echo "[entrypoint] Usando certificato Lets Encrypt"\nelse\n  ln -sf /certs/milaz.it.crt /certs/live/fullchain.pem\n  ln -sf /certs/milaz.it.key /certs/live/privkey.pem\n  echo "[entrypoint] Lets Encrypt non trovato, uso self-signed come fallback"\nfi\nexec /docker-entrypoint.sh "$@"\n' > /nginx-entrypoint.sh \
    && chmod +x /nginx-entrypoint.sh

ENTRYPOINT ["/nginx-entrypoint.sh"]
CMD ["nginx", "-g", "daemon off;"]
