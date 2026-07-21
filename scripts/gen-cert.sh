#!/usr/bin/env bash
# Genera il certificato self-signed dedicato al testing usato dal banco di prova.
#
# Scelte volute per la RIPRODUCIBILITA' delle campagne di misura:
#   - self-signed (nessun Let's Encrypt): niente rinnovi che possano interrompere
#     una misura a meta';
#   - validita' lunga (10 anni) cosi' non scade durante il progetto;
#   - SAN per milaz.it, www.milaz.it, localhost e 127.0.0.1. milaz.it e'
#     l'indirizzo STABILE con cui il backend esterno (senza IP fisso proprio)
#     raggiunge questo host; localhost/127.0.0.1 servono per i test in locale;
#   - la chiave e' volutamente leggibile (644) perche' e' un cert USA-E-GETTA di
#     test e OpenLiteSpeed la legge come utente 'nobody' dentro al container.
#
# Il backend esterno che interroga il server puo' fidarsi del cert con:
#   curl --cacert certs/milaz.it.crt https://<host>:<porta>/
set -euo pipefail

DIR="$(cd "$(dirname "$0")/../certs" && pwd)"
CRT="$DIR/milaz.it.crt"
KEY="$DIR/milaz.it.key"

openssl req -x509 -newkey rsa:2048 -sha256 -nodes \
  -days 3650 \
  -keyout "$KEY" \
  -out "$CRT" \
  -subj "/CN=milaz.it" \
  -addext "subjectAltName=DNS:milaz.it,DNS:www.milaz.it,DNS:localhost,IP:127.0.0.1"

chmod 644 "$KEY" "$CRT"

echo "Certificato self-signed generato:"
echo "  $CRT"
echo "  $KEY"
openssl x509 -in "$CRT" -noout -subject -dates -ext subjectAltName
