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
* Una richiesta di ridisegno che arriva **mentre il visore sta leggendo**
  viene messa in coda, non buttata. Sembra un dettaglio e non lo è: la
  prima lettura parte quando il documento è ancora vuoto, dura il tempo di
  compilare due megabyte di WebAssembly, e la richiesta che arriva in
  quell'istante è quella che porta il testo. Scartarla lasciava la pagina
  con il solo numero in fondo, per sempre, perché dopo nessuno richiede
  più niente.

## Le parole stanno sopra le pagine

Una pagina è un disegno, e un disegno non si seleziona, non si copia e non
risponde a un clic. Quindi sopra ogni pagina c'è **uno strato di parole**:
l'implementazione dice dove ha messo ciascuna — quale faccia, dove, di che
corpo — e quelle parole vengono appoggiate sul disegno come testo
trasparente, **nelle facce che il documento si porta dentro**. Non si vede
niente di tutto questo; quello che si ottiene è tutto ciò che da un testo
ci si aspetta e da un'immagine no.

Gli spazi fra le parole non ci sono: il formato posiziona una parola alla
volta e degli spazi non sa nulla. Vengono rimessi qui, guardando dove le
parole stanno — una linea di base nuova è una riga nuova, una molto più in
basso è un capoverso nuovo. Senza, una pagina copiata verrebbe fuori
`Deltesto,abbastanza`, che è un'anteprima da cui non si può citare.

### Dal clic al cursore, e ritorno

* **Clic su una parola**: il cursore va su quella parola nell'editor, nel
  punto del sorgente da cui è stata disegnata, e **il fuoco ci va dietro** —
  chi ha cliccato dentro il testo voleva scriverci.
* **Selezione sulla pagina**: le stesse parole vengono selezionate
  nell'editor quando il gesto finisce, mai mentre è in corso (togliere il
  fuoco a metà trascinamento butterebbe via la selezione che si sta
  facendo). Segue l'interruttore *«Selezionando in un pannello si seleziona
  nell'altro»*.
* **Cursore nell'editor**: la parola corrispondente viene marcata sulla
  pagina, e la pagina ci scorre se era fuori vista.
* **I due pannelli restano in pari per parola.** Quando l'editor scorre, le
  pagine vanno alla parola che l'editor mostra in cima.

Quest'ultimo punto è anche una correzione. Lo script che tiene in pari i due
pannelli nell'anteprima Markdown cerca i blocchi che portano scritto da che
punto del sorgente vengono, e una pagina in cui non ne trova nessuno la
manda **in cima**. Le pagine di un `.pmd` non ne hanno nessuno — non sono
HTML costruito di qui — quindi ogni clic su una parola, ogni freccia e ogni
pausa nella battitura rispedivano chi leggeva a pagina uno. Ora quella
direzione passa per le parole: l'editor dice a che carattere è arrivato, il
cammino dice quale parola è, e le pagine ci vanno. Se il cammino non ha
niente da dire, le pagine **non si muovono**, che è giusto più spesso che
mandarle da qualche parte a indovinare.

Una pagina è in piedi a 96 punti per pollice e il formato ragiona a 72,
quindi lo strato è in scala 4/3. Quando la finestra è più stretta del foglio
l'ingrandimento si riduce, **immagine e parole insieme**: scalare solo il
disegno lascerebbe le parole a prendersi i clic dove non sono più, che è il
genere di guasto che non si vede finché non si clicca.

### Come una parola ritrova il suo posto

Il pezzo delicato. L'implementazione dà le parole *impaginate*: dopo che le
righe sono state spezzate, il testo giustificato e i numeri di pagina
calcolati. Del punto del sorgente da cui venivano non resta niente.

Viene ricostruito camminando: le parole della pagina e le parole del
sorgente vanno **nello stesso ordine**, quindi si percorrono insieme una
volta sola, tenendo un'ancora nel sorgente che non torna mai indietro. È
questo che distingue il quinto «documento» del documento dal primo.

Quello che si confronta non è la parola com'è disegnata ma **le lettere e le
cifre che ha dentro**: il sorgente dice `**grassetto**,` e la pagina mostra
`grassetto,`, e gli asterischi e la virgola sono rumore per entrambi. Una
parola di sola punteggiatura — un trattino, un punto elenco — non cerca
niente.

Due regole tengono a bada quello che il documento non ha mai scritto:

* **Una finestra di quaranta parole.** Larga abbastanza per quello che c'è
  nel sorgente e sulla pagina non si vede — l'indirizzo dentro un link, la
  lingua di un blocco di codice, una chiave del front matter — e troppo
  stretta per arrivare a un titolo che un indice sta citando dall'altro
  capo del documento.
* **Una parola di un solo carattere vale solo dove ci si aspetta che sia**,
  cioè subito dopo l'ancora. Altrimenti il `7` di un piè di pagina
  troverebbe il `7` di una misura due capoversi più avanti, si porterebbe
  dietro l'ancora, e tutte le parole successive cercherebbero nel posto
  sbagliato.

Una parola che non si colloca **non fa niente**: cliccarla non muove il
cursore. Disegnata ma mai scritta — un numero di pagina, una riga di un
indice — non ha un posto dove mandare nessuno, e mandarcelo quasi sarebbe
peggio che lasciarlo dov'è.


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
* **Scorrere le pagine non muove l'editor.** La direzione contraria —
  l'editor che segue le pagine quando si scorrono queste — non c'è: le
  pagine non dicono da sole quale parola hanno in cima, e gliel'andrebbe
  chiesto a ogni scorrimento.
* **I link sulla pagina** non si aprono: l'implementazione dice dove sono
  (`links`), ma lo strato sopra la pagina per ora porta solo le parole.
* **Esportare il PDF dall'implementazione di riferimento**: il modulo sa
  già darlo (`pmd_pdf`), e sarebbe il PDF del formato invece della stampa
  di una pagina web. Non è collegato.
* **Scrivere direttamente sulla pagina**: il clic porta il cursore nel
  sorgente, e lì si scrive. Battere sulla pagina e vederla cambiare è il
  passo dopo: le parole sanno già da dove vengono, quindi quello che manca
  è infilare il tasto nel sorgente e ridisegnare. Le modifiche di
  struttura — fare un titolo, una lista, una tabella — lì non ci vanno: il
  collegamento è parola per parola, e di una struttura non sa niente.
* **I campi di un modulo** (`pmd_fill`) sono l'unica modifica che il
  formato definisce da sé: si compilano sulla pagina e tornano indietro
  come file intero. Non sono collegati.
* **Firmare**: la sezione `signature` la bozza se la tiene da parte, e
  finché non dice cosa firma una firma non c'è niente da implementare.
