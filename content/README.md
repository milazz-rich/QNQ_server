# content/ — mirror realistici per i test di carico

Questa cartella contiene i **mirror statici di siti reali** (scaricati con HTTrack)
usati come payload realistico per i test di carico HTTP/2 vs HTTP/3.

**Non è tracciata da Git** (vedi `.gitignore`): è pesante e non deve finire su
GitHub. Solo questo README è versionato.

## Come popolarla

Metti una cartella per ogni sito. Viene servita sotto il path `/content/<nome-cartella>/`:

- `content/wikipedia/index.html`  ->  `https://<host>:<porta>/content/wikipedia/`
- `content/github/index.html`     ->  `https://<host>:<porta>/content/github/`

## Come viene servita

Sia il profilo **openlitespeed** sia il profilo **caddy** montano questa cartella
in sola lettura e la espongono (H2 + H3) sotto `/content/`. La pagina minimale di
confronto A/B sta invece in `../benchmark/` ed è servita sulla root `/`.

Vedi `../AGENTS.md` per porte, avvio e dettagli.
