// The pages of a Portable Markdown document, drawn by the implementation
// the format calls its reference.
//
// `pmd.wasm` is that implementation — pmd-rs, MIT, built by
// Tools/build_pmd_wasm.sh — compiled for the web. It is handed the bytes of
// a file and answers with one SVG picture per page, so the preview shows
// the pages the format says the document has, and not an approximation of
// them drawn by this application.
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

  var drawn = null;        // what was drawn last, to leave it alone
  var reading = false;     // a reading is already on its way

  /**
   * Reads the file again and draws its pages.
   *
   * The scroll position is kept: a page is replaced only when its picture
   * has changed, so typing in the middle of a document does not throw the
   * reader back to the top of it.
   */
  function refresh() {
    if (reading) return;
    reading = true;
    fetch(window.PMD_FILE + "?" + Date.now())
      .then(function (r) { return r.arrayBuffer(); })
      .then(function (buffer) { return open(new Uint8Array(buffer)); })
      .then(function (file) {
        say(trouble(file.info));

        var pages = document.getElementById("pmd-pages");
        var count = file.info.pages || 0;
        var width = (file.info.width || 595.276) * 4 / 3;
        for (var i = 0; i < count; i++) {
          var svg = file.page(i);
          var source = "data:image/svg+xml;charset=utf-8,"
            + encodeURIComponent(svg);
          var image = pages.children[i];
          if (!image) {
            image = new Image();
            image.className = "pmd-page";
            pages.append(image);
          }
          image.style.width = width + "px";
          if (image.getAttribute("src") !== source)
            image.setAttribute("src", source);
        }
        while (pages.children.length > count)
          pages.lastElementChild.remove();
        drawn = count;
      })
      .catch(function (error) {
        say(String(error && error.message ? error.message : error));
        if (drawn === null) document.getElementById("pmd-pages").replaceChildren();
      })
      .then(function () { reading = false; });
  }

  window.pmdRefresh = refresh;
  if (document.readyState === "loading")
    document.addEventListener("DOMContentLoaded", refresh);
  else
    refresh();
})();
