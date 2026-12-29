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

**Si legge, non si convalida.** La specifica elenca una trentina di errori
di validità, e nessuno di quelli impedisce di far vedere a una persona cosa
c'è scritto nel suo documento. Un `\r` di troppo — che per la specifica è un
errore — un `asset:` che non porta a niente, una sezione fuori ordine: si
legge lo stesso. Si fermano solo le due cose senza le quali non c'è niente
da aprire: la riga `%PMD-` e il corpo.

## Perché si apre in sola lettura

Perché **questa applicazione il formato lo sa leggere e non lo sa
scrivere**, e un salvataggio che trasformasse un `.pmd` in Markdown
semplice si porterebbe via lo stile, l'impaginazione registrata e la firma.
La finestra si apre con la pergamena della sola lettura in barra del
titolo, e il file sul disco non viene toccato. Per lavorarci: Archivio ▸
Duplica, e la copia è un documento Markdown come tutti gli altri.

Scrivere un `.pmd` si potrà fare quando la bozza avrà deciso cosa firma una
firma: fino ad allora, riscriverlo vorrebbe dire rifare delle sezioni che
nessuno sa ancora come si calcolano.

## Quello che non c'è ancora

* **L'anteprima del Finder** non disegna un `.pmd`: l'estensione legge
  `net.daringfireball.markdown` e basta. Il lettore è un file solo e
  compila senza nient'altro, quindi è un pomeriggio.
* **Le direttive** del formato — `::: name`, `:field`, `:check`, gli
  attributi `{#id .class}` — restano testo: è CommonMark con delle aggiunte
  che hoedown non conosce, e inventarsi una resa sarebbe peggio che
  mostrarle come sono scritte.
* **Scrivere.** Vedi sopra.
