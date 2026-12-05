// The documentation's search (Sprint 36 S4): every `.doc-search-input` on
// the page filters the index the build writes (/search.json, from
// docs/search.json) and lists what it finds as links. The index is fetched
// from the site itself once, on the first keystroke; nothing else is asked
// of any server, and no third-party script runs.
//
// A page is found when every word typed stands in its title, its area, its
// first words, a heading or the first words under it, or a term it sets in
// bold; the title counts most, then a heading, then a term. A hit in a
// section links to that section. The arrow keys move between the field and
// the results, Enter in the field opens the first, and Escape clears the
// field and the list and returns to the field; behind the phone's search
// button, Escape in an empty field closes the panel.
(function () {
  "use strict";

  var MAX_RESULTS = 8;
  var loading = null;

  function load(url) {
    if (!loading) {
      loading = fetch(url, { credentials: "same-origin" })
        .then(function (response) {
          return response.ok ? response.json() : [];
        })
        .then(function (entries) {
          return entries.map(prepare);
        })
        .catch(function () {
          loading = null;
          return [];
        });
    }
    return loading;
  }

  // Lower case, without accents, so „Übersicht“ is found by „ubersicht“ too.
  function fold(text) {
    return String(text || "")
      .toLowerCase()
      .normalize("NFD")
      .replace(/[̀-ͯ]/g, "");
  }

  function prepare(entry) {
    var sections = (entry.sections || []).map(function (section) {
      return { h: section.h, id: section.id, head: fold(section.h), body: fold(section.t) };
    });
    var haystack = [entry.title, entry.area, entry.text, entry.terms]
      .concat(
        (entry.sections || []).map(function (section) {
          return section.h + " " + section.t;
        })
      )
      .map(fold)
      .join(" ");
    return {
      entry: entry,
      title: fold(entry.title),
      terms: fold(entry.terms),
      text: fold(entry.text) + " " + fold(entry.area),
      sections: sections,
      haystack: haystack,
    };
  }

  function score(item, words) {
    var total = 0;
    var best = null;
    var bestScore = 0;
    for (var i = 0; i < words.length; i++) {
      if (item.haystack.indexOf(words[i]) === -1) return null;
      if (item.title.indexOf(words[i]) !== -1) total += 10;
      if (item.terms.indexOf(words[i]) !== -1) total += 4;
      if (item.text.indexOf(words[i]) !== -1) total += 1;
    }
    item.sections.forEach(function (section) {
      var points = 0;
      words.forEach(function (word) {
        if (section.head.indexOf(word) !== -1) points += 6;
        if (section.body.indexOf(word) !== -1) points += 1;
      });
      if (points > bestScore) {
        bestScore = points;
        best = section;
      }
    });
    return { item: item, score: total + bestScore, section: best };
  }

  function search(items, lang, query) {
    var words = fold(query)
      .split(/\s+/)
      .filter(function (word) {
        return word.length > 1;
      });
    if (words.length === 0) return [];
    return items
      .filter(function (item) {
        return item.entry.lang === lang;
      })
      .map(function (item) {
        return score(item, words);
      })
      .filter(Boolean)
      .sort(function (a, b) {
        return b.score - a.score;
      })
      .slice(0, MAX_RESULTS);
  }

  function render(input, list, status, hits) {
    list.textContent = "";
    hits.forEach(function (hit) {
      var entry = hit.item.entry;
      var item = document.createElement("li");
      var link = document.createElement("a");
      var title = document.createElement("span");
      var where = document.createElement("span");
      link.href = entry.url + (hit.section && hit.section.id ? "#" + hit.section.id : "");
      title.className = "doc-search-title";
      title.textContent = entry.title;
      where.className = "doc-search-where";
      where.textContent = entry.area + (hit.section ? " › " + hit.section.h : "");
      link.appendChild(title);
      link.appendChild(where);
      item.appendChild(link);
      list.appendChild(item);
    });
    list.hidden = hits.length === 0;
    status.textContent = input.value.trim()
      ? hits.length
        ? input.getAttribute("data-count").replace("%n", hits.length)
        : input.getAttribute("data-none")
      : "";
  }

  function clear(input, list, status) {
    input.value = "";
    list.textContent = "";
    list.hidden = true;
    status.textContent = "";
    input.focus();
  }

  function links(list) {
    return Array.prototype.slice.call(list.querySelectorAll("a"));
  }

  Array.prototype.forEach.call(document.querySelectorAll(".doc-search-input"), function (input) {
    var list = document.getElementById(input.getAttribute("aria-controls"));
    var status = document.getElementById(input.getAttribute("aria-describedby"));
    var lang = input.getAttribute("data-lang") || "en";
    var pending = 0;

    function update() {
      var query = input.value;
      var ticket = ++pending;
      load(input.getAttribute("data-index")).then(function (items) {
        if (ticket === pending) render(input, list, status, search(items, lang, query));
      });
    }

    input.addEventListener("input", update);

    input.addEventListener("keydown", function (event) {
      var found = links(list);
      if (event.key === "ArrowDown" && found.length) {
        event.preventDefault();
        found[0].focus();
      } else if (event.key === "Enter" && found.length) {
        event.preventDefault();
        window.location.assign(found[0].href);
      } else if (event.key === "Escape" && input.value !== "") {
        event.preventDefault();
        event.stopPropagation();
        clear(input, list, status);
      }
    });

    list.addEventListener("keydown", function (event) {
      var found = links(list);
      var at = found.indexOf(document.activeElement);
      if (event.key === "ArrowDown" && at < found.length - 1) {
        event.preventDefault();
        found[at + 1].focus();
      } else if (event.key === "ArrowUp") {
        event.preventDefault();
        if (at > 0) found[at - 1].focus();
        else input.focus();
      } else if (event.key === "Escape") {
        event.preventDefault();
        event.stopPropagation();
        clear(input, list, status);
      }
    });

    // Behind a search button (the phone's top bar): opening it puts the
    // cursor in the field. The open panel covers the page under it, so it
    // closes as soon as the focus leaves it, and Escape in an empty field
    // closes it and returns to its button (the closing act's keyboard walk,
    // finding A1).
    var toggle = input.closest("details");
    if (toggle) {
      var button = toggle.querySelector("summary");
      toggle.addEventListener("toggle", function () {
        if (toggle.open) input.focus();
      });
      toggle.addEventListener("focusout", function (event) {
        if (toggle.open && event.relatedTarget && !toggle.contains(event.relatedTarget)) {
          toggle.open = false;
        }
      });
      toggle.addEventListener("keydown", function (event) {
        if (event.key === "Escape" && toggle.open && input.value === "") {
          event.preventDefault();
          toggle.open = false;
          if (button) button.focus();
        }
      });
    }
  });
})();
