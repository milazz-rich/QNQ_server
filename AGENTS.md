# QNQ_server — banco di prova HTTP/2 vs HTTP/3

Server di **test statici** usato come bersaglio di misurazione da un backend esterno,
per confrontare le prestazioni di **HTTP/2** e **HTTP/3 (QUIC)**. Il titolo della
pagina di benchmark ("QUIC is not Quick") riflette l'ipotesi del progetto: QUIC non
è automaticamente più veloce di HTTP/2.

Non c'è logica applicativa: solo web server che servono contenuto statico su H2 e H3.

## Struttura

```
QNQ_server/
├── docker-compose.yml    # 3 motori paralleli (profili) + portainer
├── .env                  # porte host
├── benchmark/            # pagina minimale di confronto A/B  -> servita su /
├── content/              # mirror realistici (gitignored)    -> servita su /content/
├── config/
│   ├── openlitespeed/    # Dockerfile + httpd_config.conf + vhconf.conf
│   ├── caddy/            # Dockerfile + Caddyfile
│   └── nginx/            # Dockerfile (macbre/nginx-http3) + nginx.conf
├── certs/                # certificato self-signed (gitignored)
└── scripts/gen-cert.sh   # rigenera il certificato self-signed
```

## Motori: tre profili paralleli, ognuno espone H2 **e** H3

I tre motori servono gli stessi contenuti esponendo **H2 (TCP) e H3/QUIC (UDP)
dalla stessa istanza e config** — così il confronto H2 vs H3 non ha variabili
confondenti dovute a server diversi. Il profilo `nginx` usa l'immagine community
`macbre/nginx-http3` (nginx recente compilato con `--with-http_v3_module`), non un
build da sorgente. Si sceglie il motore con i profili Compose:

```bash
docker compose --profile ols   up -d --build   # solo OpenLiteSpeed  (host :8443)
docker compose --profile caddy up -d --build   # solo Caddy          (host :8444)
docker compose --profile nginx up -d --build   # solo nginx          (host :8445)
docker compose --profile all   up -d --build   # tutti (confronto anche fra motori)
```

`portainer` (UI di gestione, ortogonale al benchmark) non ha profilo: parte sempre
su `:9443` e usa lo stesso certificato self-signed.

Stop / restart / log:

```bash
docker compose --profile all down            # ferma ols + caddy + nginx (portainer: down --remove-orphans)
docker compose restart ols                   # restart singolo motore
docker logs -f qnq_nginx                      # log del motore (formato di default)
```

## Porte (`.env`)

| Servizio  | Container   | Porta host        | Protocolli            |
|-----------|-------------|-------------------|-----------------------|
| ols       | qnq_ols     | `OLS_PORT`  8443  | H2 (tcp) + H3 (udp)   |
| caddy     | qnq_caddy   | `CADDY_PORT` 8444 | H2 (tcp) + H3 (udp)   |
| nginx     | qnq_nginx   | `NGINX_PORT` 8445 | H2 (tcp) + H3 (udp)   |
| portainer | portainer   | `PORTAINER_PORT` 9443 | HTTPS UI          |

Porte distinte per poter eseguire i tre motori **in parallelo** e confrontarli.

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
(`ssl_verify_result=0`, anche usando `milaz.it` come hostname), senza serve `-k`.
Per rigenerarlo: `bash scripts/gen-cert.sh` (poi `docker compose restart` dei motori).

## Log

Nessun formato di log custom: ogni motore usa il **logging di default**. Caddy non
abilita l'access log per-richiesta (solo log di runtime su stderr); OLS e nginx
scrivono l'access log nel formato di default. Si leggono con `docker logs <container>`
(nginx/Caddy) o `docker exec qnq_ols tail -f /var/www/vhosts/localhost/logs/access.log`.

## Decisioni del refactoring (2026-07-20)

1. **`content/` (ex `sites/`) fuori da Git** — mirror pesanti (~1 GB), aggiunti a
   `.gitignore` e rimossi dal tracking. La **storia Git è stata riscritta** per
   purgare tutti i vecchi mirror (automationexercise, demoblaze, lambdatest,
   parabank, prestashop) che gonfiavano `.git` a 772 MB, seguita da `force-push`.
2. **Un solo motore espone sia H2 sia H3** — eliminata la separazione http2/quic in
   container distinti e la vecchia `QUIC/nginx` **rotta** (immagine `nginx` standard,
   senza modulo QUIC). Ogni motore espone entrambi i protocolli da una sola config e
   resta selezionabile come profilo parallelo.
3. **`prod` rimosso** — serviva il dominio reale `milaz.it` con Let's Encrypt su :443
   e andava in conflitto di porta con l'ex `http2_paths`. Fuori scopo per un banco
   test-only self-signed.
4. **Let's Encrypt / `certbot` rimossi** — sostituiti dal cert self-signed dedicato.
   `portainer` è stato ripuntato dal cert LE al cert self-signed.

### Aggiornamenti (2026-07-21)

5. **Terzo motore: `nginx`** — aggiunto come profilo parallelo usando l'immagine
   community `macbre/nginx-http3` (nginx 1.31 con `--with-http_v3_module`), non un
   build da sorgente. H3 verificato empiricamente con `curl --http3-only`.
6. **Log custom rimossi** — tolto il formato JSON per-richiesta da Caddy e OLS (non
   usato; su OLS il logging del protocollo QUIC si era rivelato inaffidabile). Ogni
   motore torna al logging di default.

## Ambiente

- Host: Ubuntu 26.04 LTS, Docker Engine (`docker.service`). Tutto gira in container.
- Per l'accesso dall'esterno servono aperte (host): `OLS_PORT`/`CADDY_PORT`/`NGINX_PORT`
  in **TCP e UDP** (H3 usa UDP) e `PORTAINER_PORT` in TCP. Verificare il firewall
  (`ufw`) di conseguenza.
