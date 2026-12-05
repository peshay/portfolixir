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

  if (!("IntersectionObserver" in window)) return;

  function mark(id) {
    links.forEach(function (link) {
      var current = link.getAttribute("href") === "#" + id;
      link.classList.toggle("is-active", current);
      if (current) link.setAttribute("aria-current", "location");
      else link.removeAttribute("aria-current");
    });
  }

  var observer = new IntersectionObserver(
    function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) mark(entry.target.id);
      });
    },
    { rootMargin: "0px 0px -70% 0px" }
  );
  headings.forEach(function (heading) {
    observer.observe(heading);
  });
})();
