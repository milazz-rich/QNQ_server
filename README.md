# QNQ_server

Configurazione dei tre motori web sotto test — **Caddy**, **OpenLiteSpeed**,
**nginx** — usata per il confronto HTTP/2 vs HTTP/3 del progetto di tesi
"QUIC is not Quick". Ogni motore gira in due ambienti paralleli, **container
Docker** e **VM KVM/libvirt**, e serve lo stesso contenuto statico su H2 (TCP)
e H3/QUIC (UDP) dalla stessa istanza. Il tutto è raggiunto dall'esterno tramite
regole di port forwarding (Docker `ports:` e DNAT `iptables` per le VM).

> **Nota importante**: a differenza di `QNQ_client`/`qnq-ui`, questo non è un
> progetto "clona e avvia identico ovunque". Descrive un'infrastruttura legata
> a un host fisico specifico — il server di casa dietro il dominio `milaz.it`,
> con port forwarding sul router e regole `iptables` sull'host. L'ambiente
> Docker si può avviare da zero su qualunque macchina con Docker; l'ambiente
> KVM no — richiede VM già provisionate su questo host esatto.

## Prerequisiti

- **Docker** e **Docker Compose** (plugin `docker compose`, v2) — per
  l'ambiente Docker.
- **libvirt/KVM** — per l'ambiente VM, solo se si lavora su questo host
  specifico (le VM non sono ricreabili da un comando).
- **Accesso amministrativo all'host** (root/sudo) — necessario per leggere o
  modificare le regole `iptables`/DNAT e la configurazione di rete del router.
  Questo accesso esiste solo sull'host reale del progetto: su una macchina
  diversa non è replicabile, perché non è previsto che lo sia.

## Struttura del repository

```
QNQ_server/
├── docker-compose.yml    # i tre motori come profili Compose + portainer
├── .env                  # porte host esposte
├── benchmark/            # pagina minimale di confronto A/B
├── content/              # mirror di siti reali per test di carico (gitignored)
├── config/
│   ├── caddy/            # Caddyfile
│   ├── openlitespeed/    # httpd_config.conf, vhconf.conf
│   └── nginx/            # nginx.conf
├── certs/                # certificato self-signed (gitignored)
└── scripts/gen-cert.sh   # rigenera il certificato self-signed
```

Per l'elenco completo di file e dettagli di configurazione vedi
[AGENTS.md](AGENTS.md).

## Come avviare l'ambiente Docker

Un motore alla volta, o tutti insieme:

```bash
docker compose --profile caddy up -d --build   # solo Caddy   (porta 8444)
docker compose --profile ols   up -d --build   # solo OpenLiteSpeed (porta 8443)
docker compose --profile nginx up -d --build   # solo nginx   (porta 8445)
docker compose --profile all   up -d --build   # tutti e tre insieme
```

Verifica che un motore risponda (esempio con Caddy, porta 8444):

```bash
curl --cacert certs/milaz.it.crt --resolve milaz.it:8444:127.0.0.1 https://milaz.it:8444/
```

Output atteso: l'HTML della pagina di benchmark (`benchmark/index.html`), con
`HTTP/2 200`.

Per fermare tutto:

```bash
docker compose --profile all down
```

## Come funziona l'ambiente KVM

Le tre VM libvirt (`vm-ols`, `vm-caddy`, `vm-nginx`) devono già esistere e
essere provisionate su questo host — non c'è un comando che le crea da zero.
Per verificarle:

```bash
# Stato delle VM
virsh list --all

# Motore attivo dentro una VM (via SSH con la chiave dedicata)
ssh -i ~/.ssh/vm_automation tesi@192.168.122.13 "systemctl is-active caddy"
```

Le porte esterne (9443-9445) sono raggiunte tramite regole DNAT su `iptables`
dell'host: **non testarle con `curl` verso `127.0.0.1` o dall'interno delle
VM stesse** (non attraversano correttamente il percorso NAT) — serve un
client su una rete diversa da quella delle VM. Dettagli completi in
[AGENTS.md](AGENTS.md).

## Verifica rapida dei sei endpoint

| Porta | Motore        | Ambiente | Comando di verifica |
|-------|---------------|----------|----------------------|
| 8443  | OpenLiteSpeed | Docker   | `curl --cacert certs/milaz.it.crt --resolve milaz.it:8443:127.0.0.1 https://milaz.it:8443/` |
| 8444  | Caddy         | Docker   | `curl --cacert certs/milaz.it.crt --resolve milaz.it:8444:127.0.0.1 https://milaz.it:8444/` |
| 8445  | nginx         | Docker   | `curl --cacert certs/milaz.it.crt --resolve milaz.it:8445:127.0.0.1 https://milaz.it:8445/` |
| 9443  | OpenLiteSpeed | KVM (vm-ols)   | `curl --cacert certs/milaz.it.crt --resolve milaz.it:9443:<IP-LAN-host> https://milaz.it:9443/` |
| 9444  | Caddy         | KVM (vm-caddy) | `curl --cacert certs/milaz.it.crt --resolve milaz.it:9444:<IP-LAN-host> https://milaz.it:9444/` |
| 9445  | nginx         | KVM (vm-nginx) | `curl --cacert certs/milaz.it.crt --resolve milaz.it:9445:<IP-LAN-host> https://milaz.it:9445/` |

Per gli endpoint KVM il comando va lanciato da un client su una rete diversa
da quella delle VM (es. da un altro dispositivo sulla LAN, non dall'host
stesso) — vedi la nota sul NAT hairpin in [AGENTS.md](AGENTS.md).

## Porte, certificati e dominio

Tutti gli endpoint sono raggiungibili tramite il dominio `milaz.it` su porte
non standard, con un certificato TLS **self-signed** (scelto per non dover
gestire rinnovi durante le misure): un warning del browser è atteso, non un
errore. I dettagli tecnici completi (generazione del certificato, gestione
delle porte, regole di rete) sono in [AGENTS.md](AGENTS.md).

## Per approfondire

[AGENTS.md](AGENTS.md) contiene l'architettura di rete completa (port
forwarding, regole `iptables`/DNAT, NAT hairpin), la storia dei fix applicati
(header Alt-Svc) e i dettagli di configurazione di ciascun motore.
