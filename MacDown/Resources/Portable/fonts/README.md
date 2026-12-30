# I caratteri che un .pmd si porta dietro

Un file Portable Markdown deve contenere i caratteri con cui è composto:
senza un font dentro, l'implementazione di riferimento non lo impagina e
chi lo apre non vede niente. Questi cinque file sono quelli che il
compilatore del formato usa quando non gliene vengono dati altri — Noto
Serif e Noto Sans Mono, ridotti al testo latino — e MacDown Next li scrive
dentro ogni documento che non porta già uno stile suo.

Vengono da `crates/pmd-compile/fonts` di
[pmd-rs](https://github.com/portable-markdown/pmd-rs), copiati senza
modifiche.

| File | Faccia |
|:--|:--|
| `serif-regular.ttf` | Noto Serif, tondo |
| `serif-italic.ttf` | Noto Serif, corsivo |
| `serif-bold.ttf` | Noto Serif, nero |
| `serif-bold-italic.ttf` | Noto Serif, nero corsivo |
| `mono-regular.ttf` | Noto Sans Mono, per il codice |

Copyright 2022 The Noto Project Authors
(<https://github.com/notofonts/latin-greek-cyrillic>), SIL Open Font
License 1.1: il testo della licenza è in `OFL.txt`, e va distribuito
insieme ai file.

Un documento scritto con questi caratteri compone il latino, gli accenti e
la punteggiatura; per un alfabeto che non c'è — greco, cirillico, emoji —
l'anteprima dice quale faccia manca, e lo stile del documento può nominare
altri font con `@font-face` e `%PMD:asset`.
