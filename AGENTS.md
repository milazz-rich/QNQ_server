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

## Ambiente Docker

- Host: Ubuntu 26.04 LTS, bare metal (`systemd-detect-virt` → `none`), root filesystem
  su partizione ext4 reale (`/dev/sdb5`) — non effimero, nessun cloud-init attivo.
- Docker Engine (`docker.service`) esegue i tre motori come container.
- `ufw` **non è installato** su questo host (rimosso in una manutenzione precedente).
  Il filtraggio/forwarding è gestito direttamente con `iptables`/`netfilter-persistent`
  (vedi sezione "Ambiente KVM" più sotto per il dettaglio completo).
- Per l'accesso dall'esterno servono aperte: `OLS_PORT`/`CADDY_PORT`/`NGINX_PORT` in
  **TCP e UDP** (H3 usa UDP) e `PORTAINER_PORT` in TCP.

## Ambiente KVM (VM libvirt) — motori nativi in parallelo a Docker

Oltre ai tre container Docker, lo stesso confronto H2/H3 gira anche su **tre VM
libvirt native** (stesso trio di motori, ma installati direttamente nell'OS della VM
via systemd, non containerizzati) — utile per misurare senza l'overhead/isolamento di
Docker come variabile.

| VM         | IP interna       | Motore (systemd)  | Porta host (NAT) |
|------------|-------------------|--------------------|-------------------|
| `vm-ols`   | 192.168.122.12    | `lshttpd.service`  | `9443`            |
| `vm-caddy` | 192.168.122.13    | `caddy.service`    | `9444`            |
| `vm-nginx` | 192.168.122.11    | `nginx.service`    | `9445`            |

Le VM sono sulla rete NAT `default` di libvirt (`192.168.122.0/24`, gateway
`192.168.122.1` = l'host), autostart abilitato (`virsh list --autostart --all`,
symlink in `/etc/libvirt/qemu/autostart/`). Ogni VM serve da `/srv/content/` e
`/srv/benchmark/` (ownership: `nobody:nogroup` su vm-ols, `caddy:caddy` su vm-caddy,
`nginx:nginx` su vm-nginx). Per aggiungere/aggiornare contenuto: sincronizzare in
staging su `~/deploy/content/<sito>/` (utente `tesi`, scrivibile), poi promuovere con
`sudo cp -a` in `/srv/content/<sito>/` e `sudo chown -R` all'utente del motore.
Accesso SSH alle VM: chiave dedicata `~/.ssh/vm_automation` (`ssh -i ~/.ssh/vm_automation tesi@<IP>`).

### Come le porte 9443-9445 raggiungono le VM: NAT/DNAT su iptables

L'host espone le VM sulla sua interfaccia LAN reale (`enp2s0`, IP `192.168.1.3`)
tramite **regole DNAT in `iptables`** (non un reverse proxy):

```
PREROUTING: tcp/udp dpt:9443 -> DNAT 192.168.122.12:443   (vm-ols)
PREROUTING: tcp/udp dpt:9444 -> DNAT 192.168.122.13:443   (vm-caddy)
PREROUTING: tcp/udp dpt:9445 -> DNAT 192.168.122.11:443   (vm-nginx)
FORWARD:    ACCEPT tcp/udp dpt:443 verso ciascuna delle tre IP delle VM
```

Persistenza: regole salvate in `/etc/iptables/rules.v4` (`sudo netfilter-persistent
save`), ripristinate al boot dal servizio `netfilter-persistent.service` (enabled).

### Diagnosi persistenza NAT (2026-08-11): causa e verifica

**Sintomo riportato**: le regole NAT per 9443-9445 sembravano "perse" dopo un
riavvio dell'host, nonostante fossero state salvate con `netfilter-persistent save`
(pattern già visto in passato anche con l'autostart delle VM).

**Cause escluse dopo indagine sistematica:**
- *`netfilter-persistent` non abilitato/non eseguito* — escluso: `enabled`, gira
  correttamente ad ogni boot, **prima** di Docker e libvirtd (`Before=network-pre.target`,
  quindi molto presto nel boot).
- *`ufw` in conflitto* — escluso: non è nemmeno installato su questo host.
- *Filesystem effimero / host che si "resetta"* (per spiegare sia la perdita delle
  regole NAT sia quella, separata, dell'autostart VM con un'unica causa a monte) —
  escluso: host bare metal, ext4 reale, nessun cloud-init.
- *Docker che sovrascrive la tabella `nat` condivisa* — Docker **tocca** il
  sottosistema netfilter ad ogni avvio (log: `"Deleting nftables IPv4/IPv6 rules"`,
  cancella/ricrea una propria tabella nftables `docker-bridges`), ma questa tabella è
  **separata** da quella (`ip nat`, via `iptables-nft`) dove vivono le nostre regole
  DNAT — verificato empiricamente (vedi sotto) che non le tocca, a patto che l'ordine
  di boot resti "netfilter-persistent prima di Docker" (che è l'ordine attuale, non
  imposto esplicitamente da una dipendenza systemd ma di fatto garantito da
  `netfilter-persistent`'s `Before=network-pre.target` contro `docker.service`'s
  `After=network-online.target`, molto più a valle nel boot).

**Due insidie scoperte durante la diagnosi (probabile vera origine dei falsi
allarmi passati), non collegate alla persistenza:**
1. **`curl https://127.0.0.1:PORT/` non è un test valido per una regola DNAT in
   `PREROUTING`** — il traffico generato localmente verso `127.0.0.1` non attraversa
   `PREROUTING` come farebbe traffico arrivato da un'interfaccia reale. Un test del
   genere può risultare "funzionante" solo per coincidenza (es. un processo terzo in
   ascolto sulla stessa porta) o fallire sempre, a prescindere dallo stato reale delle
   regole NAT.
2. **NAT hairpin/loopback**: una richiesta originata **da una delle VM** (quindi
   dalla stessa sottorete `192.168.122.0/24` delle VM di destinazione) verso l'IP
   dell'host (`192.168.122.1:944x`) fallisce sempre con l'attuale configurazione,
   perché manca una regola di masquerade per il traffico "a ferro di cavallo": la VM
   di destinazione risponde direttamente alla VM sorgente (stessa rete L2),
   bypassando l'host, e la risposta arriva "dalla persona sbagliata" (scartata con
   RST). **Non riguarda un client realmente esterno** (fuori da 192.168.122.0/24, es.
   un altro dispositivo LAN o un backend remoto), la cui risposta deve comunque
   transitare dall'host come gateway — verificato che quel percorso funziona
   correttamente. Conclusione pratica: **non testare mai queste porte dall'interno
   delle VM stesse**; usare sempre un client su una rete diversa da `192.168.122.0/24`.

**Verifica di persistenza eseguita (riavvio controllato reale, non solo restart di
servizio):**
- Stato pre-riavvio registrato: 6 regole DNAT + 6 regole FORWARD presenti, 3 VM
  `running`, timestamp 2026-08-11 11:42:08 UTC.
- `sudo reboot` eseguito realmente (confermato via `uptime`: host ripartito, boot
  ~11:44:59 UTC, contro l'uptime precedente che risaliva a ore prima).
- Ordine di boot osservato nei log (`journalctl -b`):
  `netfilter-persistent` (11:44:59, ripristina le regole) → `libvirtd` (11:45:00) →
  `docker` (11:45:01-06, "Deleting nftables... docker-bridges" — non correlato).
- Post-riavvio: **tutte e 6 le regole DNAT e le 6 regole FORWARD presenti**, le 3 VM
  **ripartite da sole** (autostart funzionante), i 4 container Docker ripartiti da
  soli. **Connettività confermata funzionante da un client reale sulla LAN**
  (`https://192.168.1.3:9443/`, `:9444/`, `:9445/`, testato da telefono/laptop dopo
  il riavvio).

## Fix header Alt-Svc: porta interna vs porta esterna reale (2026-08-23)

**Sintomo**: tutti e tre i motori, su tutti e sei gli endpoint (Docker + KVM),
annunciavano `Alt-Svc: h3=":443"` — la porta HTTPS interna standard — invece
della porta esterna reale su cui il client si e' effettivamente connesso
(es. `:8444` per Caddy Docker, `:9444` per vm-caddy). Un client che segue
correttamente la scoperta HTTP/3 via Alt-Svc (senza forzare esplicitamente il
protocollo) tentava quindi la connessione QUIC sulla porta sbagliata e falliva.

**Causa**: in tutti e sei i casi il motore ascolta internamente su `:443`
(container Docker o VM), mentre e' Docker (`ports:`) o l'host (DNAT iptables,
vedi sopra) a rimappare quella porta su quella esterna reale. Nessuno dei tre
motori ha "consapevolezza" del NAT: Caddy e OpenLiteSpeed generano l'header
Alt-Svc automaticamente in base alla porta del listener, non a quella con cui
il client si e' effettivamente connesso; nginx qui aveva l'header impostato a
mano, ma con un valore statico non aggiornato (`:443` invece della porta reale).

**Fix per motore** (verificato empiricamente, vedi sotto):

- **nginx** (Docker e KVM): l'header non e' auto-generato dal modulo HTTP/3 di
  `macbre/nginx-http3` — va impostato a mano con `add_header Alt-Svc`. Bastava
  correggere il valore statico: `h3=":443"` -> `h3=":8445"` (Docker,
  [nginx.conf](config/nginx/nginx.conf)) risp. `h3=":9445"` (vm-nginx, file
  live `/etc/nginx/conf.d/default.conf`). Nessun'altra modifica necessaria.
- **Caddy** (Docker e KVM): Caddy genera l'header automaticamente in base alla
  porta del blocco sito (`:443`), e non la porta reale. A differenza di OLS,
  pero', un `header Alt-Svc "h3=\":<porta>\"; ma=2592000"` esplicito nel
  Caddyfile **sovrascrive correttamente** quello automatico (testato: nessuna
  duplicazione, il client vede solo il valore esplicito). Applicato in
  [Caddyfile](config/caddy/Caddyfile) (Docker, `:8444`) e nel Caddyfile live
  della VM `/etc/caddy/Caddyfile` (vm-caddy, `:9444`).
- **OpenLiteSpeed** (Docker e KVM): **nessuna direttiva disponibile** per
  disaccoppiare la porta annunciata in Alt-Svc da quella del listener — ne'
  nella WebAdmin console ne' nei file di config diretti (verificato anche via
  binary strings: non esiste una chiave tipo `altSvcPort`). Un tentativo di
  sovrascrivere l'header con `extraHeaders` nel contesto del vhost **fallisce
  silenziosamente**: OLS lo genera comunque e lo sostituisce a valle. L'unico
  fix affidabile (confermato empiricamente) e' far ascoltare il listener
  direttamente sulla porta esterna reale invece che su `:443`:
  - Docker: `listener HTTPS { address *:8443 ... }` in
    [httpd_config.conf](config/openlitespeed/httpd_config.conf) + mapping
    porte in [docker-compose.yml](docker-compose.yml) cambiato da
    `"${OLS_PORT:-8443}:443/..."` a `"${OLS_PORT:-8443}:8443/..."`. **Se
    `OLS_PORT` cambia in `.env`, va aggiornato manualmente anche `address` nel
    listener** (non c'e' templating/env-substitution nell'immagine).
  - vm-ols: stessa modifica su `/usr/local/lsws/conf/httpd_config.conf`
    (`address *:9443`), che ha richiesto **anche** l'aggiornamento della
    regola DNAT su host (`9443 -> 192.168.122.12:443` diventa
    `9443 -> 192.168.122.12:9443`), fatto dall'operatore umano (nessun sudo
    interattivo disponibile nella sessione che ha applicato il fix).

**Insidia scoperta durante l'aggiornamento della regola DNAT per vm-ols
(2026-08-23), non collegata all'Alt-Svc ma alla struttura della chain
FORWARD** — utile per futuri cambi di porta: le regole `ACCEPT` per
vm-caddy/vm-nginx (dpt 443) sono posizionate **prima** delle chain
`LIBVIRT_FWX/FWI/FWO` nella chain `FORWARD`; una nuova regola aggiunta con
`iptables -A FORWARD ...` finisce invece **in fondo**, cioe' **dopo** quelle
chain libvirt — che scartano il traffico prima che la nuova regola venga mai
raggiunta (`Connection refused` anche con DNAT e listener corretti). Fix:
inserire con `iptables -I FORWARD 3 ...` (stessa posizione delle regole
esistenti), non semplicemente accodare con `-A`. Controllare sempre
`iptables -L FORWARD -n -v --line-numbers` per verificare che le regole
`ACCEPT` verso le VM restino sopra le chain `LIBVIRT_FW*`.

**Verifica eseguita — tutti e sei gli endpoint confermati con la porta esterna
corretta**:
- Docker (tutti e tre): `curl -sI` conferma Alt-Svc con la porta corretta
  (`:8443`/`:8444`/`:8445`); scoperta HTTP/3 end-to-end confermata con
  `curl --alt-svc <cache> https://...` (due richieste, la seconda sale
  automaticamente a HTTP/3 — **senza** `--http3` forzato) usando l'immagine
  `ymuski/curl-http3` (curl locale non ha supporto HTTP/3 compilato).
- KVM (tutti e tre, verificati da un client realmente esterno sulla LAN, non
  dall'host stesso — vedi nota NAT hairpin sopra): `curl -sI -k
  https://192.168.1.3:9443|9444|9445/` conferma Alt-Svc con la porta corretta
  su vm-ols, vm-caddy, vm-nginx rispettivamente.

**Se il problema si ripresenta, punto di partenza diagnostico (in ordine):**
1. `sudo cat /etc/iptables/rules.v4 | grep 944` — le regole sono nel file salvato?
   Se manca qualcosa: qualcuno ha fatto un `save` più recente senza quelle regole, o
   il `save` originale non è mai andato a buon fine (ricreare e verificare con `cat`
   che sia stato scritto).
2. `systemctl is-enabled netfilter-persistent` + `sudo journalctl -b -u netfilter-persistent`
   — il servizio è abilitato e ha effettivamente girato in questo boot?
3. `sudo journalctl -b | grep -E 'netfilter|docker.service|libvirtd'` — l'ordine è
   ancora "netfilter-persistent prima di Docker"? Se un aggiornamento di systemd o
   del pacchetto Docker cambia l'ordine di avvio relativo, questa è la prima cosa da
   ricontrollare.
4. `sudo iptables -t nat -L PREROUTING -n --line-numbers | grep 944` e
   `sudo iptables -L FORWARD -n | grep 192.168.122` — le regole sono effettivamente
   caricate in kernel ora?
5. **Testare da un client davvero esterno** (altro dispositivo LAN, mai da
   `127.0.0.1` né dall'interno di una delle VM — vedi le due insidie sopra).
