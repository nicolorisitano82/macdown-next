# Portable Markdown: un documento in un file di testo solo

Il 2026 ha portato l'ennesimo contenitore per il Markdown, e questa volta
non è un contenitore. **Portable Markdown** (`.pmd`,
[portablemarkdown.com](https://portablemarkdown.com)) non è uno zip come il
Textpack, non è una cartella come il Textbundle: è **un file di testo**, che
si apre in qualunque editor, e che si porta dietro anche le figure.

Com'è fatto, dalla sua specifica:

```
%PMD-0.1
%PMD:meta
title: Verbale
author: Ada
%PMD:body
# Verbale

![la rete](asset:rete)
%PMD:asset rete image/png base64
iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ…
%PMD:end
```

Prima riga `%PMD-<versione>`, ultima riga `%PMD:end`, e in mezzo delle
sezioni che cominciano per `%PMD:`. Obbligatorie sono **due**: `meta` e
`body`. Le altre sono facoltative e servono a cose che qui non c'entrano —
`style` (un CSS ridotto), `layout` (l'impaginazione già calcolata, riga per
riga), `form`, `comments`, e una `signature` che la bozza si tiene da parte
per quando ci sarà.

## Cosa legge MacDown Next

**Il corpo.** Lo dice la specifica stessa del layout: *un programma che
vuole il contenuto legge il body*. Quindi un `.pmd` si apre e dentro c'è il
documento:

| Nel file | Nell'editor |
|---|---|
| `%PMD:meta` | front matter, che questa applicazione già sa mostrare e tenere fuori dall'anteprima |
| `%PMD:body` | il testo, con l'escape `\%PMD:` ridato |
| `%PMD:asset` | la figura stessa, scritta come `data:` dentro il link |
| `style`, `layout`, `form`, `comments`, `signature` | restano nel file |

Le chiavi dei metadati si ripetono — `author` tre volte sono tre autori —
quindi quelle che si ripetono diventano una lista YAML e le altre una riga.
Un valore che YAML leggerebbe a modo suo (`Di questo: e di quello`, `#tag`)
viene messo fra virgolette.

Le figure diventano `data:` e non file: aprire il documento di qualcun
altro non è il momento di scrivere roba accanto al suo file. Un `asset:`
che non trova la sua figura **resta scritto com'era** — dire che manca è
più onesto di un'immagine rotta.

## Tre cose misurate, non supposte

**La prima riga, non l'estensione.** `.pmd` è anche l'estensione dei
documenti di Adobe PageMaker, e la specifica lo dice da sé: a riconoscere un
PMD è la riga `%PMD-`. Quindi il riconoscimento guarda i **byte** — non il
testo decodificato, perché un file con dentro byte che non sono UTF-8 è
comunque un file che dichiara cosa voleva essere, e «non è UTF-8» è una
risposta diversa da «non è un PMD».

**Il base64 si decodifica stretto.** `NSData` sa ignorare i caratteri che
non riconosce, e con quell'opzione una sezione di spazzatura diventa
un'immagine vuota senza dire niente. Gli a capo li toglie già il lettore —
la specifica dice che vanno ignorati — e quello che resta deve decodificarsi
o è `bad-base64`, che è il nome che gli dà la specifica.

**Quello che c'è davanti all'intestazione si scavalca.** Un file scritto
altrove può avere un BOM — tre byte invisibili che il formato vieta — o una
riga vuota prima di `%PMD-`. Rifiutare per quello il documento di qualcuno
non aiuta nessuno, ed è la stessa ragione per cui i ritorni a capo di
Windows si tolgono invece di far fallire la lettura.

**Un `.pmd` che non lo è si apre lo stesso, e lo dice.** Se il contenuto non
si legge come PMD — non comincia con `%PMD-`, oppure non ha un corpo — il
documento si apre **come testo** e smette di essere un documento PMD: così
sullo schermo c'è comunque il file, e il salvataggio successivo non può
riscriverlo come un PMD il cui corpo è il testo di un PMD. L'applicazione
dice cosa non andava.

**Si legge, non si convalida.** La specifica elenca una trentina di errori
di validità, e nessuno di quelli impedisce di far vedere a una persona cosa
c'è scritto nel suo documento. Un `\r` di troppo — che per la specifica è un
errore — un `asset:` che non porta a niente, una sezione fuori ordine: si
legge lo stesso. Si fermano solo le due cose senza le quali non c'è niente
da aprire: la riga `%PMD-` e il corpo.

## Due formati, e si sceglie quale

L'applicazione scrive **o** Markdown **o** PMD, mai metà dell'uno e metà
dell'altro, e quale dei due lo decide il documento:

* **⌘N** fa un documento Markdown, come sempre;
* **⌃⌘N** (Archivio ▸ Nuovo Portable Markdown) ne fa uno che si scrive in un
  file solo;
* **aprire un `.pmd`** apre un documento che si scrive in PMD, e aprire un
  `.md` uno che si scrive in Markdown.

Non è una preferenza. Una preferenza vorrebbe dire che ⌘N fa cose diverse in
giorni diversi: i due formati servono a lavori diversi, non a persone
diverse. In barra del titolo un documento PMD porta la sua targhetta, perché
un documento nuovo mai salvato non ha un nome che lo dica.

**Incollare un PMD intero** nell'editor non lascia il sorgente lì: il
documento viene letto come se fosse stato aperto — metadati in front
matter, figure al loro posto, stile tenuto da parte — e il documento
adotta il formato se era vuoto. Un ⌘Z riporta il sorgente com'era
incollato, un secondo ⌘Z toglie l'incolla: la lettura è un passo a sé.

Si cambia idea con **Archivio ▸ Scrivi come Portable Markdown…** (o ▸ Scrivi
come Markdown…): è un salvataggio con nome nell'altro formato, e il file di
prima resta dov'è. Complementari, appunto: Markdown è un file fra file, con
le immagini accanto; PMD è un file solo che se le porta dietro. Lo stesso
documento, due modi di consegnarlo.

## Cosa succede quando si scrive

| Nell'editor | Nel file |
|---|---|
| front matter | `%PMD:meta`, una riga per voce, le liste come chiavi ripetute |
| il testo | `%PMD:body`, con una barra rovesciata in più sulle righe che sembrerebbero marcatori |
| `![x](rete.png)` | `%PMD:asset rete.png image/png base64`, e il link diventa `asset:rete.png` |
| `![x](data:image/png;base64,…)` | lo stesso, come sezione invece che come riga lunghissima |
| `![x](https://…)` | resta l'indirizzo, **e l'applicazione dice quali** |

Il base64 va a capo a 76 colonne: il formato ignora gli a capo, e un file di
testo che nessuno può scorrere non è un file di testo.

Un SVG entra come **testo** e non come base64 — si legge e si confronta —
tranne quando dentro ha una riga che comincia per `%PMD:`, che chiuderebbe
la sezione dove sta: allora entra in base64.

## L'anteprima è quella del formato, non la nostra

Un PMD non è Markdown con qualche sezione intorno: ha le direttive
(`::: contents`, `:: page-break`), gli attributi `{#id .title}`, i
riferimenti di pagina `:page{of=why}`, uno stile che decide i margini e
l'impaginazione — e soprattutto ha **le pagine**. Reso come Markdown
normale, quel documento mostra le direttive come testo e un'impaginazione
che non è la sua: non è un'approssimazione, è un altro documento.

Quindi l'anteprima di un documento in modalità PMD **non la disegna questa
applicazione**. Il formato ha un'implementazione di riferimento —
[pmd-rs](https://github.com/portable-markdown/pmd-rs), MIT — ed è quella,
compilata come modulo WebAssembly, che sta dentro il bundle
(`Resources/Portable/pmd.wasm`, 2 MB). L'applicazione le passa i byte del
documento e lei risponde con **un SVG per pagina**; l'anteprima li mette in
colonna, uno sotto l'altro, con l'ombra del foglio.

Il risultato non *assomiglia* a quello di
[portablemarkdown.com](https://portablemarkdown.com): è lo stesso, perché è
lo stesso programma a disegnarlo. Dove va a capo una riga, dove finisce una
pagina e che numero porta un rimando sono decisi dall'implementazione che
definisce il formato.

* Il modulo si compila una volta per pagina caricata; una modifica al testo
  è un **ridisegno dentro la pagina già aperta**, non un ricaricamento, così
  chi scrive non perde il punto in cui stava leggendo.
* Quello che l'implementazione contesta — un carattere che manca, un
  `asset:` che non c'è — compare in cima all'anteprima, con la riga.
* Il modulo versionato nel repository si rifà con `Tools/build_pmd_wasm.sh`,
  che prende la revisione fissata dentro lo script e la compila. Chi
  compila MacDown non ha bisogno di Rust: il `.wasm` è già lì.

## I caratteri che il file si porta dentro

Un `.pmd` senza un font dentro **non si impagina affatto**: l'implementazione
risponde `no-font` e non disegna niente, qui come in qualunque altro lettore
del formato. Non è un dettaglio estetico, è la differenza fra un documento e
una pagina bianca.

Quindi un documento che non porta uno stile suo viene scritto con lo stile
che il compilatore del formato scrive, e con **le facce che quello stile
nomina**: Noto Serif (tondo, corsivo, nero, nero corsivo) e Noto Sans Mono
per il codice, ridotti al testo latino — 128 KB in tutto, gli stessi file
che usa `pmd compile`. La licenza (SIL Open Font License) viaggia nel
commento in testa allo stile, come vuole.

Un documento che **uno stile ce l'ha già** non viene toccato: è di chi l'ha
scritto. E le facce che quello stile nomina tornano nel file anche quando
nel corpo non compaiono — un carattere è un asset come una figura, e un
giro di apertura e salvataggio che lo lasciasse indietro restituirebbe un
documento che non si vede più.

## Quello che un file si porta dietro

Aprire e salvare non deve costare niente a chi il file l'ha scritto. Quindi
`style`, `form`, `comments` e qualunque sezione che questa applicazione non
conosce **tornano nel file parola per parola**. Una prova lo misura nel modo
più diretto che c'è: un `.pmd` letto e riscritto è **lo stesso file, byte
per byte** — escape delle righe compreso, nome delle figure compreso (una
figura che non è cambiata torna con il nome che aveva).

Due sezioni fanno eccezione, e per una ragione: `layout` e `signature`
parlano del **testo com'era**. Appena il testo cambia descrivono una cosa
che non c'è più, e un file che dice di essere impaginato e firmato quando
non lo è sarebbe peggio di un file che non lo dice. Vengono lasciate fuori,
e l'applicazione **dice quali**, insieme agli indirizzi che non ha potuto
portare dentro e alle righe di front matter che nei metadati non ci stanno.

## Quello che non c'è ancora

* **L'anteprima del Finder** non disegna un `.pmd`: l'estensione legge
  `net.daringfireball.markdown` e basta. Il lettore è un file solo e
  compila senza nient'altro, quindi è un pomeriggio.
* **L'editor** mostra il corpo come Markdown, quindi lì le direttive e gli
  attributi restano scritti come sono: è il testo del documento. A renderli
  è l'anteprima, che li disegna come li disegna il formato.
* **Esportare il PDF dall'implementazione di riferimento**: il modulo sa
  già darlo (`pmd_pdf`), e sarebbe il PDF del formato invece della stampa
  di una pagina web. Non è collegato.
* **Selezionare il testo nell'anteprima**: le pagine sono disegni, e il
  livello di testo invisibile che li rende selezionabili non c'è ancora.
* **Firmare**: la sezione `signature` la bozza se la tiene da parte, e
  finché non dice cosa firma una firma non c'è niente da implementare.
