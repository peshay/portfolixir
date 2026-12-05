// Folds the rules of a look-up page (Sprint 36 R2, board 03 A): under
// "How it is calculated" / „So wird gerechnet“ every section (h3) becomes a
// fold whose summary is its heading, and every subsection (h4) a fold inside
// it; where the rules are one section, its subsections are the folds. The rules stay plain Markdown in the source, so each heading keeps the
// id the site gives it; without this script the page shows them all open.
//
// A link to a heading inside a fold (an old link of the single-page
// handbook lands here through its redirect) opens the folds around it and
// scrolls to it, on load and whenever the address's #anchor changes.
(function () {
  "use strict";

  var main = document.querySelector("main.docs-content");
  if (!main) return;
  var start = main.querySelector("h2#how-it-is-calculated, h2#so-wird-gerechnet");
  if (!start) return;

  function isHeading(node, levels) {
    return node.nodeType === 1 && levels.indexOf(node.tagName) !== -1;
  }

  // Wraps each heading of the level(s) `tag` among `nodes` with what follows
  // it, up to the next such heading or one of a level in `stops`, into a fold.
  function fold(nodes, tag, stops, className) {
    var tags = [].concat(tag);
    var folds = [];
    var current = null;
    nodes.forEach(function (node) {
      if (isHeading(node, stops)) {
        current = null;
        return;
      }
      if (isHeading(node, tags)) {
        var details = document.createElement("details");
        details.className = className;
        var summary = document.createElement("summary");
        node.parentNode.insertBefore(details, node);
        summary.appendChild(node);
        details.appendChild(summary);
        current = details;
        folds.push(details);
        return;
      }
      if (current) current.appendChild(node);
    });
    return folds;
  }

  var after = [];
  for (var node = start.nextSibling; node; node = node.nextSibling) after.push(node);

  // A page whose rules are one section with subsections folds the section's
  // opening rules under its heading and each subsection beside it: one fold
  // around everything would only repeat the page's title (the closing act's
  // design critic, finding D5).
  var sections = after.filter(function (node) {
    return isHeading(node, ["H3"]);
  });
  var subsections = after.filter(function (node) {
    return isHeading(node, ["H4"]);
  });
  if (sections.length === 1 && subsections.length > 0) {
    fold(after, ["H3", "H4"], ["H2"], "doc-fold");
  } else {
    fold(after, "H3", ["H2"], "doc-fold").forEach(function (details) {
      var inner = Array.prototype.slice.call(details.childNodes, 1);
      fold(inner, "H4", ["H2", "H3"], "doc-fold doc-fold--sub");
    });
  }

  function reveal() {
    var id = decodeURIComponent(window.location.hash.slice(1));
    if (!id) return;
    var target = document.getElementById(id);
    if (!target) return;
    for (var el = target.parentNode; el && el !== main; el = el.parentNode) {
      if (el.tagName === "DETAILS") el.open = true;
    }
    target.scrollIntoView();
  }

  reveal();
  window.addEventListener("hashchange", reveal);
})();
