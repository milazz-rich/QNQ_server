# QNQ_server — banco di prova HTTP/2 vs HTTP/3

Server di **test statici** usato come bersaglio di misurazione da un backend esterno,
per confrontare le prestazioni di **HTTP/2** e **HTTP/3 (QUIC)**. Il titolo della
pagina di benchmark ("QUIC is not Quick") riflette l'ipotesi del progetto: QUIC non
è automaticamente più veloce di HTTP/2.

Non c'è logica applicativa: solo web server che servono contenuto statico su H2 e H3.

## Struttura

```
QNQ_server/
├── docker-compose.yml    # 2 motori paralleli (profili) + portainer
├── .env                  # porte host
├── benchmark/            # pagina minimale di confronto A/B  -> servita su /
├── content/              # mirror realistici (gitignored)    -> servita su /content/
├── config/
│   ├── openlitespeed/    # Dockerfile + httpd_config.conf + vhconf.conf
│   └── caddy/            # Dockerfile + Caddyfile
├── certs/                # certificato self-signed (gitignored)
└── scripts/gen-cert.sh   # rigenera il certificato self-signed
```

## Motori: due profili paralleli, ognuno espone H2 **e** H3

Entrambi i motori servono gli stessi contenuti esponendo **H2 (TCP) e H3/QUIC (UDP)
dalla stessa istanza e config** — così il confronto H2 vs H3 non ha variabili
confondenti dovute a server diversi. Si sceglie il motore con i profili Compose:

```bash
docker compose --profile ols   up -d --build   # solo OpenLiteSpeed  (host :8443)
docker compose --profile caddy up -d --build   # solo Caddy          (host :8444)
docker compose --profile all   up -d --build   # entrambi (confronto anche fra motori)
```

`portainer` (UI di gestione, ortogonale al benchmark) non ha profilo: parte sempre
su `:9443` e usa lo stesso certificato self-signed.

Stop / restart / log:

```bash
docker compose --profile all down            # ferma ols + caddy (portainer con: down --remove-orphans)
docker compose restart ols                   # restart singolo motore
docker logs -f qnq_caddy                      # access log JSON (Caddy, su stdout)
docker exec qnq_ols tail -f /var/www/vhosts/localhost/logs/access.log   # access log OLS (file)
```

## Porte (`.env`)

| Servizio  | Container   | Porta host        | Protocolli            |
|-----------|-------------|-------------------|-----------------------|
| ols       | qnq_ols     | `OLS_PORT`  8443  | H2 (tcp) + H3 (udp)   |
| caddy     | qnq_caddy   | `CADDY_PORT` 8444 | H2 (tcp) + H3 (udp)   |
| portainer | portainer   | `PORTAINER_PORT` 9443 | HTTPS UI          |

Porte distinte per poter eseguire i due motori **in parallelo** e confrontarli.

## Endpoint

| Path                     | Contenuto                                            |
|--------------------------|------------------------------------------------------|
| `/`                      | `benchmark/index.html` — pagina minimale A/B         |
| `/content/<sito>/`       | mirror realistico da `content/<sito>/` (test di carico) |

Esempi (verificano anche il certificato self-signed, vedi sotto):

```bash
curl --cacert certs/milaz.it.crt --resolve milaz.it:8443:127.0.0.1 https://milaz.it:8443/
curl --cacert certs/milaz.it.crt --resolve milaz.it:8444:127.0.0.1 https://milaz.it:8444/content/wikipedia/
```

## Certificato TLS: self-signed dedicato al testing

Scelta voluta (niente Let's Encrypt) per **riproducibilità**: nessun rinnovo che
possa interrompere una campagna di misure. Generato da `scripts/gen-cert.sh`:

- self-signed, RSA 2048, **validità 10 anni**;
- SAN: `milaz.it`, `www.milaz.it`, `localhost`, `127.0.0.1`;
- la chiave è volutamente `644` (cert **usa-e-getta**; OpenLiteSpeed la legge come
  utente `nobody` dentro al container).

Il backend esterno deve fidarsi del cert con `--cacert certs/milaz.it.crt` (curl
altrimenti rifiuta un self-signed). Verificato: con `--cacert` la verifica passa
(`ssl_verify_result=0`), senza serve `-k`. Per rigenerarlo: `bash scripts/gen-cert.sh`.

## Log strutturati (JSON, per richiesta)

- **Caddy** — access log JSON su **stdout** (`docker logs qnq_caddy`). Include
  `request.proto` (`HTTP/2.0` | `HTTP/3.0`), `ts`, `request.uri`, `duration`
  (tempo di risposta), `status`, `size`, più `tls.proto` (`h2`|`h3`). È la fonte
  **affidabile** per il protocollo negoziato per-richiesta.
- **OpenLiteSpeed** — access log JSON su file
  (`/var/www/vhosts/localhost/logs/access.log`): `time`, `remote`, `request`,
  `status`, `bytes`, `resp_us` (µs).
  - Il valore di `logFormat` va **senza** virgolette esterne, altrimenti OLS
    avvolge la riga in virgolette e produce JSON non valido.
  - **Limite noto**: OLS marca le richieste **QUIC/HTTP3 come `HTTP/1.1`** nel campo
    `request` (`%r`); da questo log non si distingue H2 da H3 in modo affidabile.
    Per il protocollo negoziato usare Caddy, oppure misurare a livello di
    connessione lato client.

## Decisioni del refactoring (2026-07-20)

1. **`content/` (ex `sites/`) fuori da Git** — mirror pesanti (~1 GB), aggiunti a
   `.gitignore` e rimossi dal tracking. La **storia Git è stata riscritta** per
   purgare tutti i vecchi mirror (automationexercise, demoblaze, lambdatest,
   parabank, prestashop) che gonfiavano `.git` a 772 MB, seguita da `force-push`.
2. **Motore unico per H2 e H3** — eliminate le varianti ridondanti/rotte:
   - `QUIC/nginx` era **rotta** (immagine `nginx` standard, senza modulo QUIC);
   - le varianti nginx e la separazione http2/quic in container distinti sono state
     rimosse. Ora ogni motore (OLS, Caddy) espone entrambi i protocolli da una sola
     config, e i due motori restano selezionabili come profili paralleli.
3. **`prod` rimosso** — serviva il dominio reale `milaz.it` con Let's Encrypt su :443
   e andava in conflitto di porta con l'ex `http2_paths`. Fuori scopo per un banco
   test-only self-signed.
4. **Let's Encrypt / `certbot` rimossi** — sostituiti dal cert self-signed dedicato.
   `portainer` è stato ripuntato dal cert LE al cert self-signed.

## Ambiente

- Host: Ubuntu 26.04 LTS, Docker Engine (`docker.service`). Tutto gira in container.
- Per l'accesso dall'esterno servono aperte (host): `OLS_PORT`/`CADDY_PORT` in
  **TCP e UDP** (H3 usa UDP) e `PORTAINER_PORT` in TCP. Verificare il firewall
  (`ufw`) di conseguenza.
