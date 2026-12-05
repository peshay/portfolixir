// „Auf dieser Seite“ / "On this page" (Sprint 36 S3, board 03): the list of
// the page's h2s, drawn by the layout's two places for it, the right column
// at desk width and the fold-out above the text on the phone. Both stay
// hidden on a page without an h2. The link of the section being read is
// marked. No dependency, no request.
(function () {
  "use strict";

  var article = document.querySelector(".doc-article");
  if (!article) return;

  var headings = Array.prototype.filter.call(article.querySelectorAll("h2[id]"), function (heading) {
    return !heading.closest(".doc-toc-fold, .doc-pager");
  });
  if (headings.length === 0) return;

  var links = [];
  Array.prototype.forEach.call(document.querySelectorAll(".doc-toc-list"), function (list) {
    headings.forEach(function (heading) {
      var item = document.createElement("li");
      var link = document.createElement("a");
      link.href = "#" + heading.id;
      link.textContent = heading.textContent.trim();
      item.appendChild(link);
      list.appendChild(item);
      links.push(link);
    });
    var holder = list.closest(".doc-toc, .doc-toc-fold");
    holder.hidden = false;
  });

  // The fold-out closes once a section is chosen, so the text shows.
  var fold = document.querySelector(".doc-toc-fold");
  if (fold) {
    fold.addEventListener("click", function (event) {
      if (event.target.closest("a")) fold.open = false;
    });
  }

  // The section being read is the last whose heading has passed a line just
  // under the top of the window (below the phone's sticky bar), or the first
  // while none has, and the last once the page is scrolled to its end. It is
  // worked out from the headings' positions on scroll, on load and after a
  // jump, so a jump to a section marks that section and not the one an
  // observer last saw enter (the closing act's keyboard walk, finding A2).
  function mark(id) {
    links.forEach(function (link) {
      var current = link.getAttribute("href") === "#" + id;
      link.classList.toggle("is-active", current);
      if (current) link.setAttribute("aria-current", "location");
      else link.removeAttribute("aria-current");
    });
  }

  var LINE = 150;

  function current() {
    var page = document.documentElement;
    if (window.innerHeight + window.scrollY >= page.scrollHeight - 2 && window.scrollY > 0) {
      return headings[headings.length - 1].id;
    }
    var line = Math.min(LINE, window.innerHeight * 0.3);
    var id = headings[0].id;
    for (var i = 0; i < headings.length; i++) {
      if (headings[i].getBoundingClientRect().top <= line) id = headings[i].id;
      else break;
    }
    return id;
  }

  // A jump to a section marks it even where the page is too short to bring
  // its heading to the top, until the reader scrolls on from there.
  var jumped = null;

  function fromAddress() {
    var id = decodeURIComponent(window.location.hash.slice(1));
    var hit = headings.some(function (heading) {
      return heading.id === id;
    });
    jumped = hit ? { id: id, y: window.scrollY } : null;
  }

  var queued = false;
  function update() {
    if (queued) return;
    queued = true;
    window.requestAnimationFrame(function () {
      queued = false;
      if (jumped && Math.abs(window.scrollY - jumped.y) > 4) jumped = null;
      mark(jumped ? jumped.id : current());
    });
  }

  window.addEventListener("scroll", update, { passive: true });
  window.addEventListener("resize", update);
  window.addEventListener("hashchange", function () {
    fromAddress();
    update();
  });
  window.addEventListener("load", function () {
    fromAddress();
    update();
  });
  fromAddress();
  update();
})();
