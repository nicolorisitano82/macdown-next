// The pages of a Portable Markdown document, drawn by the implementation
// the format calls its reference.
//
// `pmd.wasm` is that implementation — pmd-rs, MIT, built by
// Tools/build_pmd_wasm.sh — compiled for the web. It is handed the bytes of
// a file and answers with one SVG picture per page, so the preview shows
// the pages the format says the document has, and not an approximation of
// them drawn by this application.
//
// Over each picture goes a layer of words. The implementation says where
// it put every word — which face, where, how big — and those words are
// laid over the page as transparent text, in the very faces the document
// carries. None of it can be seen: what it gives is everything a reader
// expects of text and a picture cannot do. Words can be selected and
// copied, and a click lands on a word rather than on a pixel, which is
// what lets the editor put the caret where the reader pointed.
//
// A classic script rather than a module: the preview is served through a
// scheme of its own, and module scripts over a custom scheme are not a road
// worth taking. The page sets PMD_WASM and PMD_FILE before loading this,
// and calls pmdRefresh() when the document has changed.

(function () {
  "use strict";

  var decoder = new TextDecoder();
  var compiled;

  /** Compiles the module, once per page. */
  function compile() {
    if (!compiled) {
      compiled = fetch(window.PMD_WASM)
        .then(function (r) { return r.arrayBuffer(); })
        .then(function (b) { return WebAssembly.compile(b); });
      compiled.catch(function () { compiled = undefined; });
    }
    return compiled;
  }

  /** An open file: its pages, and what it says about itself. */
  function PmdFile(exports, bytes) {
    this.exports = exports;
    this.give(bytes);
    this.info = JSON.parse(decoder.decode(this.answer("pmd_open")));
  }

  /** Writes what the next call reads into the memory of the module. */
  PmdFile.prototype.give = function (bytes) {
    var at = this.exports.pmd_input(bytes.length);
    new Uint8Array(this.exports.memory.buffer, at, bytes.length).set(bytes);
  };

  /** Calls a function of the module and copies its answer out. */
  PmdFile.prototype.answer = function (name, arg) {
    var ok = arg === undefined
      ? this.exports[name]() : this.exports[name](arg);
    // The memory may have grown during the call, so it is looked up after.
    var at = this.exports.pmd_result();
    var bytes = new Uint8Array(
      this.exports.memory.buffer, at, this.exports.pmd_result_len()).slice();
    if (!ok) throw new Error(decoder.decode(bytes));
    return bytes;
  };

  /** A page as an SVG document. Pages are counted from zero. */
  PmdFile.prototype.page = function (index) {
    return decoder.decode(this.answer("pmd_page", index));
  };

  /** The words, links and fields of a page, and where each one sits. */
  PmdFile.prototype.text = function (index) {
    return JSON.parse(decoder.decode(this.answer("pmd_text", index)));
  };

  /** The font file of a face, as the document carries it. */
  PmdFile.prototype.face = function (index) {
    return this.answer("pmd_face", index);
  };

  /** The pages as a PDF file. */
  PmdFile.prototype.pdf = function () {
    return this.answer("pmd_pdf");
  };

  /** Opens the bytes of a file. */
  function open(bytes) {
    return compile().then(function (module) {
      return WebAssembly.instantiate(module, {}).then(function (instance) {
        return new PmdFile(instance.exports, bytes);
      });
    });
  }

  /** Says what went wrong, where the pages would be. */
  function say(what) {
    var box = document.getElementById("pmd-problems");
    box.textContent = what || "";
    box.hidden = !what;
  }

  /** What the implementation says is wrong with the file, as lines. */
  function trouble(info) {
    var problems = info.problems || [];
    var lines = problems.map(function (problem) {
      if (typeof problem === "string") return problem;
      var where = problem.line ? "riga " + problem.line + ": " : "";
      var code = problem.code ? " (" + problem.code + ")" : "";
      return where + (problem.message || "") + code;
    });
    if (!lines.length && info.valid === false)
      lines.push((window.PMD_SAYS && window.PMD_SAYS.noLayout)
                 || "This document does not lay out.");
    return lines.join("\n");
  }

  /** Tells the application something, when it is listening. */
  function tell(message) {
    try {
      window.webkit.messageHandlers.macdownPortable.postMessage(message);
    } catch (e) { /* Opened in a browser rather than in the application. */ }
  }

  // --------------------------------------------------------- the faces

  var faceCount = -1;      // how many faces the loaded families cover
  var metrics = [];        // the shape of each, as fractions of its size

  /** Base64 of bytes, in pieces: a font is too long for one apply(). */
  function base64(bytes) {
    var text = "", step = 0x8000;
    for (var i = 0; i < bytes.length; i += step)
      text += String.fromCharCode.apply(null, bytes.subarray(i, i + step));
    return btoa(text);
  }

  /**
   * How far the baseline of this family sits from the top of its letters,
   * measured rather than assumed: the implementation places a word by its
   * baseline, CSS places text by the top of its box, and only the font
   * knows the distance between the two.
   */
  function measured(family) {
    var canvas = measured.canvas
      || (measured.canvas = document.createElement("canvas"));
    var ink = canvas.getContext("2d");
    ink.font = '100px "' + family + '"';
    var box = ink.measureText("Hxdgp");
    var up = box.fontBoundingBoxAscent;
    var down = box.fontBoundingBoxDescent;
    if (typeof up !== "number") up = box.actualBoundingBoxAscent || 75;
    if (typeof down !== "number") down = box.actualBoundingBoxDescent || 25;
    return { up: up / 100, down: down / 100 };
  }

  /**
   * Installs the faces the document carries, so the layer is written in
   * the same letters as the page under it.
   *
   * Once per viewer rather than at every keystroke: a face is a hundred
   * kilobytes and typing does not change it. A document that swaps a font
   * while it is open keeps the old letters in its layer until the preview
   * is opened again — and since the layer cannot be seen, what that costs
   * is a word box a shade off, not a word anybody can read.
   */
  function faces(file) {
    var count = file.info.faces || 0;
    if (count === faceCount) return Promise.resolve();

    var rules = [], wanted = [];
    for (var i = 0; i < count; i++) {
      var family = "pmd-face-" + i;
      try {
        rules.push('@font-face{font-family:"' + family + '";src:url(data:'
                   + 'font/ttf;base64,' + base64(file.face(i))
                   + ') format("truetype");}');
        wanted.push(family);
      } catch (e) { /* A face the document does not actually carry. */ }
    }

    var sheet = document.getElementById("pmd-faces");
    if (!sheet) {
      sheet = document.createElement("style");
      sheet.id = "pmd-faces";
      document.head.append(sheet);
    }
    sheet.textContent = rules.join("\n");

    return Promise.all(wanted.map(function (family) {
      return document.fonts.load('100px "' + family + '"')
        .catch(function () { return null; });
    })).then(function () {
      metrics = wanted.map(measured);
      faceCount = count;
    });
  }

  // --------------------------------------------------------- the layer

  var spans = [];          // every word of every page, in drawn order
  var said = null;         // the words as last told to the application
  var marked = null;       // the word the editor's caret is in

  /** Lays the words of one page over its picture.
   *
   * Gives back the words and the elements that carry them, so that a page
   * whose picture has not changed can keep the ones it already has.
   */
  function cover(layer, page, scale) {
    var words = [], carried = [];
    var made = document.createDocumentFragment();
    var line = null;
    page.words.forEach(function (word) {
      var face = word[0], x = word[1], baseline = word[2];
      var size = word[3], text = word[4];
      var shape = metrics[face] || { up: 0.75, down: 0.25 };

      // What separates this word from the one before it, so that a reader
      // who selects a paragraph and copies it gets a paragraph rather than
      // thewordsrunningtogether. The words are placed one by one and know
      // nothing of the spaces between them: the spaces are put back here,
      // from where the words sit — a new baseline is a new line, and a
      // baseline well below the last is a new paragraph.
      if (line !== null && baseline !== line) {
        made.append(document.createTextNode(
          baseline - line > size * 1.8 ? "\n\n" : "\n"));
      } else if (line !== null) {
        made.append(document.createTextNode(" "));
      }
      line = baseline;

      var span = document.createElement("span");
      span.textContent = text;
      span.style.left = (x * scale) + "px";
      // A line box one em tall carries its baseline (1 + up - down) / 2
      // of the way down, half-leading and all. This is that, backwards.
      span.style.top =
        ((baseline - size * (1 + shape.up - shape.down) / 2) * scale) + "px";
      span.style.fontSize = (size * scale) + "px";
      span.style.fontFamily = '"pmd-face-' + face + '"';
      words.push(text);
      carried.push(span);
      made.append(span);
    });
    layer.replaceChildren(made);
    return { words: words, spans: carried };
  }

  /** The number of the word a node sits in, or null. */
  function wordOf(node) {
    var element = node && node.nodeType === 3 ? node.parentElement : node;
    if (!element || !element.closest) return null;
    var span = element.closest(".pmd-layer span");
    if (!span) return null;
    var index = parseInt(span.getAttribute("data-i"), 10);
    return isNaN(index) ? null : index;
  }

  /** Shrinks the pages to the width there is, both layers together. */
  function fit(width) {
    var pages = document.getElementById("pmd-pages");
    var room = document.documentElement.clientWidth - 24;
    // Zoom rather than a transform: a transform would leave the pages
    // taking up the room they no longer fill, while the words went on
    // catching clicks where they used to be — the sort of fault nobody
    // sees until they click one.
    pages.style.zoom = (room > 0 && room < width) ? (room / width) : 1;
    fit.width = width;
  }

  window.addEventListener("resize", function () {
    if (fit.width) fit(fit.width);
  });

  /** Marks the word the editor's caret is in, and no other. */
  window.pmdShow = function (index) {
    if (marked) marked.classList.remove("pmd-here");
    marked = null;
    var span = spans[index];
    if (!span) return;
    span.classList.add("pmd-here");
    marked = span;
    var box = span.getBoundingClientRect();
    var tall = document.documentElement.clientHeight;
    if (box.bottom < 0 || box.top > tall)
      span.scrollIntoView({ block: "center" });
  };

  /** Puts the pages where the editor is, by the word at the top of it.
   *
   * The pages have no blocks with source offsets in them — they have
   * words, which is more than enough to keep the two sides pointing at the
   * same sentence. A word of -1 is the editor being above the first word
   * anybody wrote, which is the top.
   */
  window.pmdScrollTo = function (index) {
    var span = spans[index];
    if (!span) {
      if (index < 0) window.scrollTo(0, 0);
      return;
    }
    var box = span.getBoundingClientRect();
    window.scrollTo(0, Math.max(0, box.top + window.scrollY - 24));
  };

  /** The word nearest a point on the same line, for a click that missed.
   *
   * A reader clicking to put the caret somewhere clicks the gap between
   * two words as often as a word, and a click that did nothing would look
   * like a page that does not answer.
   */
  function nearest(layer, x, y) {
    var best = null, closest = Infinity, after = false;
    var all = layer.querySelectorAll("span");
    for (var i = 0; i < all.length; i++) {
      var box = all[i].getBoundingClientRect();
      if (y < box.top || y > box.bottom) continue;
      var away = x < box.left ? box.left - x : (x > box.right ? x - box.right : 0);
      if (away < closest) {
        closest = away;
        best = all[i];
        after = x > box.right;
      }
    }
    return best && { span: best, end: after };
  }

  document.addEventListener("click", function (event) {
    var index = wordOf(event.target);
    if (index === null) {
      // Not on a word: the nearest one on that line, with the caret at
      // whichever of its ends the reader was pointing at.
      var layer = event.target && event.target.closest
        ? event.target.closest(".pmd-layer") : null;
      var near = layer && nearest(layer, event.clientX, event.clientY);
      if (!near) return;
      var which = parseInt(near.span.getAttribute("data-i"), 10);
      window.pmdShow(which);
      tell({
        kind: "click",
        index: which,
        offset: near.end ? near.span.textContent.length : 0
      });
      return;
    }
    // Which letter of the word was pointed at, so the caret lands where
    // the reader pointed rather than at the start of the word.
    var offset = 0;
    try {
      var caret = document.caretRangeFromPoint(event.clientX, event.clientY);
      if (caret && caret.startContainer
          && caret.startContainer.nodeType === 3
          && wordOf(caret.startContainer) === index)
        offset = caret.startOffset;
    } catch (e) { /* No caret where they clicked. */ }
    // Marked here rather than waited for: the application is about to put
    // the caret in that word, and a page that answers the click at once
    // is a page that feels like it was clicked.
    window.pmdShow(index);
    tell({ kind: "click", index: index, offset: offset });
  });

  // Words picked out of a page reach the editor when the gesture is over,
  // never while it is still being made: taking the focus away mid-drag
  // would throw away the selection the reader was making.
  document.addEventListener("mouseup", function () {
    var selection = document.getSelection();
    if (!selection || selection.isCollapsed) return;
    var from = wordOf(selection.anchorNode);
    var to = wordOf(selection.focusNode);
    if (from === null || to === null) return;
    tell({
      kind: "selection",
      from: Math.min(from, to),
      to: Math.max(from, to)
    });
  });

  // --------------------------------------------------------- the pages

  var drawn = null;        // what was drawn last, to leave it alone
  var reading = false;     // a reading is already on its way
  var pending = false;     // and the document changed while it was

  /**
   * Reads the file again and draws its pages.
   *
   * The scroll position is kept: a page is replaced only when its picture
   * has changed, so typing in the middle of a document does not throw the
   * reader back to the top of it.
   */
  function refresh() {
    // A reading is already on its way, and what it is reading is older
    // than what the document says now. Dropping this would leave the
    // pages showing the state the file was in when the fetch began —
    // which, for the first reading of all, is an empty document.
    if (reading) {
      pending = true;
      return;
    }
    reading = true;
    fetch(window.PMD_FILE + "?" + Date.now())
      .then(function (r) { return r.arrayBuffer(); })
      .then(function (buffer) { return open(new Uint8Array(buffer)); })
      .then(function (file) {
        say(trouble(file.info));
        return faces(file).then(function () { draw(file); });
      })
      .catch(function (error) {
        say(String(error && error.message ? error.message : error));
        if (drawn === null) {
          document.getElementById("pmd-pages").replaceChildren();
          spans = [];
        }
      })
      .then(function () {
        reading = false;
        if (pending) {
          pending = false;
          refresh();
        }
      });
  }

  /** Draws every page of an open file, and says what is written on them. */
  function draw(file) {
    var pages = document.getElementById("pmd-pages");
    var count = file.info.pages || 0;
    var width = (file.info.width || 595.276) * 4 / 3;
    var scale = 4 / 3;
    var words = [];

    spans = [];
    marked = null;
    for (var i = 0; i < count; i++) {
      var sheet = pages.children[i];
      if (!sheet) {
        sheet = document.createElement("div");
        sheet.className = "pmd-sheet";
        sheet.append(new Image(), document.createElement("div"));
        sheet.firstElementChild.className = "pmd-page";
        sheet.lastElementChild.className = "pmd-layer";
        pages.append(sheet);
      }
      var image = sheet.firstElementChild;
      var layer = sheet.lastElementChild;
      var source = "data:image/svg+xml;charset=utf-8,"
        + encodeURIComponent(file.page(i));

      sheet.style.width = width + "px";
      image.style.width = width + "px";
      var changed = image.getAttribute("src") !== source;
      if (changed)
        image.setAttribute("src", source);

      // A page whose picture has not changed keeps the words it has:
      // rebuilding them would throw away a selection somebody was making
      // in it, and would ask the module for a layout nobody needed.
      if (changed || !sheet.pmdWords)
        sheet.pmdWords = cover(layer, file.text(i), scale);

      // The numbers are the page's own count made into the whole
      // document's, since a page that gained a word moves every word
      // after it.
      var built = sheet.pmdWords;
      for (var k = 0; k < built.spans.length; k++) {
        var at = String(words.length);
        if (built.spans[k].getAttribute("data-i") !== at)
          built.spans[k].setAttribute("data-i", at);
        words.push(built.words[k]);
        spans.push(built.spans[k]);
      }
    }
    while (pages.children.length > count)
      pages.lastElementChild.remove();
    drawn = count;
    fit(width);
    // How many times the pages have been drawn. The viewer says it out
    // loud so that a test can hold it to the promise that an ask which
    // arrives mid-reading is answered rather than quietly dropped.
    window.pmdDrawn = (window.pmdDrawn || 0) + 1;

    // One string rather than thousands of them: the words cross to the
    // application at every keystroke, and handing over a list of four
    // thousand costs more than laying the pages out did.
    var all = words.join("\n");
    if (all !== said) {
      said = all;
      tell({ kind: "words", text: all });
    }
  }

  window.pmdRefresh = refresh;
  if (document.readyState === "loading")
    document.addEventListener("DOMContentLoaded", refresh);
  else
    refresh();
})();
