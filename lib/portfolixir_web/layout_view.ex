defmodule PortfolixirWeb.LayoutView do
  use Phoenix.Component

  def render("root.html", assigns) do
    conn = assigns[:conn]
    locale = assigns[:locale] || (conn && conn.assigns[:locale]) || "en"
    # The request's CSP nonce (#382) reaches the layout the same two ways the
    # locale does; PortfolixirWeb.ContentSecurityPolicy assigns it.
    csp_nonce = assigns[:csp_nonce] || (conn && conn.assigns[:csp_nonce])
    # Sprint 24 P2: the rail the operator left collapsed, remembered by
    # PortfolixirWeb.RailScope, is in the first render, so a full page load
    # never shows the expanded sidebar first. A boolean, never the cookie's
    # content; the root layout outlives a live redirect, and the SidebarRail
    # hook keeps the rail there.
    rail = if conn && PortfolixirWeb.RailScope.collapsed?(conn), do: "collapsed"
    # Sprint 26 P1 (I22): the privacy mode of the request, for a hook that
    # draws a hidden figure in a tooltip (its accessible name). A word, never
    # the cookie's content.
    privacy = conn && PortfolixirWeb.PrivacyMode.on?(conn)
    # A plain Map.put: the root layout is rendered both by LiveView (tracked
    # assigns) and by the session controller (a plain map, #764).
    assigns =
      assigns
      |> Map.put(:locale, locale)
      |> Map.put(:csp_nonce, csp_nonce)
      |> Map.put(:rail, rail)
      |> Map.put(:privacy, privacy)

    ~H"""
    <!DOCTYPE html>
    <html
      lang={@locale}
      data-rail={@rail}
      data-privacy={@privacy && "on"}
      data-privacy-label={@privacy && PortfolixirWeb.PrivacyMode.label()}
    >
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="color-scheme" content="light dark" />
        <meta name="csrf-token" content={Phoenix.Controller.get_csrf_token()} />
        <link rel="icon" href="/favicon.svg" type="image/svg+xml" />
        <link rel="alternate icon" href="/favicon.ico" />
        <link rel="apple-touch-icon" href="/apple-touch-icon.png" />
        <script id="theme-boot" nonce={@csp_nonce}>
          (function () {
            var mode = null;
            var accent = null;
            try { mode = window.localStorage && window.localStorage.getItem("portfolixir-theme"); } catch (_) {}
            if (["system", "light", "dark"].indexOf(mode) === -1) {
              mode = "system";
            }
            try { accent = window.localStorage && window.localStorage.getItem("portfolixir-accent"); } catch (_) {}
            if (["violet", "teal", "coral"].indexOf(accent) === -1) {
              accent = "violet";
            }
            document.documentElement.dataset.theme = mode;
            document.documentElement.dataset.accent = accent;
          })();
        </script>
        <link rel="stylesheet" href="/app.css" />
        <title>Portfolixir</title>
      </head>
      <body>
        <%= @inner_content %>
        <script id="connection-line-script" nonce={@csp_nonce}>
          // The shell's line for a page without its live connection. A page
          // that waits for it is grey where its figures will stand, and says
          // nothing else. On its own and ahead of the client's files, so it
          // speaks when those do not arrive either.
          //
          // It counts the seconds it was awake, not the clock: a laptop that
          // wakes gets its five seconds to connect again. LiveView marks the
          // page as connected and takes the mark off when the connection
          // goes; leaving for another page keeps it, so a slow page is no
          // lost connection.
          (function () {
            var PATIENCE = 5;
            var without = 0;
            window.setInterval(function () {
              var line = document.getElementById("connection-line");
              if (!line) return;
              without = document.querySelector("[data-phx-main].phx-connected") ? 0 : without + 1;
              var words = without >= PATIENCE ? line.getAttribute("data-words") : "";
              // Written once, so a screen reader says it once.
              if (line.textContent !== words) line.textContent = words;
            }, 1000);
          })();
        </script>
        <script src="/vendor/phoenix.min.js">
        </script>
        <script src="/vendor/phoenix_live_view.min.js">
        </script>
        <script id="live-view-client-script" nonce={@csp_nonce}>
          (function () {
            // Every destructive control carries data-confirm (#765), unless a
            // destructive dialog is itself its one confirmation — the release
            // of manual quotes, the delete of a booking (U1, #912), the
            // deletes of a classification, a category and a view (V4, #894):
            // one confirmation, never two. The page loads no phoenix_html script,
            // so the attribute is honoured here: one capture-phase listener
            // ahead of LiveView's own, cancelling the click before phx-click
            // can see it.
            document.addEventListener("click", function (event) {
              var target = event.target && event.target.closest && event.target.closest("[data-confirm]");
              if (!target) { return; }
              if (!window.confirm(target.getAttribute("data-confirm"))) {
                event.preventDefault();
                event.stopImmediatePropagation();
              }
            }, true);

            var csrfTokenElement = document.querySelector("meta[name='csrf-token']");
            var csrfToken = csrfTokenElement && csrfTokenElement.getAttribute("content");

            if (!window.Phoenix || !window.LiveView || !csrfToken) {
              return;
            }

            var Hooks = {};

            window.Portfolixir = window.Portfolixir || {};

            // How much smaller `el` is drawn than it is laid out: 1, but in the
            // stage of „Widget hinzufügen“, which draws a wide widget smaller
            // (`WidgetAdd`). A hook that measures with getBoundingClientRect
            // and writes px divides by it: the one is the page's px, the other
            // the element's own.
            window.Portfolixir.drawnScale = function (el) {
              var drawn = el.getBoundingClientRect().width;
              var wide = el.offsetWidth;
              return !wide || Math.abs(drawn - wide) < 1 ? 1 : drawn / wide;
            };

            // The privacy mode (Sprint 26 P1, I22): a display string the
            // server built carries a hidden figure as the constant text
            // "••••", never the figure. Written into a tooltip, each one is
            // drawn as the same bar the server draws in markup (look C);
            // everything else stays text.
            var PRIVACY_TEXT = "\u2022\u2022\u2022\u2022";
            window.Portfolixir.writeMaskedText = function (node, text) {
              var parts = String(text).split(PRIVACY_TEXT);
              node.textContent = "";
              parts.forEach(function (part, index) {
                if (index > 0) {
                  var bar = document.createElement("span");
                  bar.className = "pf-mask";
                  bar.setAttribute("role", "img");
                  bar.setAttribute("aria-label", document.documentElement.getAttribute("data-privacy-label") || "hidden");
                  node.appendChild(bar);
                }
                if (part) node.appendChild(document.createTextNode(part));
              });
            };

            // CSS properties we need to bake into the exported SVG so the
            // file renders the same as on-screen without our stylesheet.
            // The last four carry J5 A's rule ③, the values inside the plot
            // (the closing act's edge-case finding 1): without paint-order
            // the halo paints over the glyphs, without the other three a
            // value falls back to end-anchoring in the gutter.
            window.Portfolixir._CHART_EXPORT_PROPS = [
              "fill", "fill-opacity", "stroke", "stroke-opacity",
              "stroke-width", "stroke-dasharray", "stroke-linecap",
              "stroke-linejoin", "opacity",
              "font-family", "font-size", "font-weight", "color",
              "paint-order", "text-anchor", "dominant-baseline", "transform",
              "r", "scale", "transform-box", "transform-origin"
            ];

            window.Portfolixir._inlineStyles = function (sourceEl, cloneEl) {
              var props = window.Portfolixir._CHART_EXPORT_PROPS;
              var srcStyle = window.getComputedStyle(sourceEl);
              // What the screen leaves out (a phone most of a cycle's labels)
              // is not in the file either.
              if (srcStyle.display === "none") {
                cloneEl.setAttribute("style", "display:none");
                return;
              }
              var decls = [];
              for (var i = 0; i < props.length; i++) {
                var name = props[i];
                var value = srcStyle.getPropertyValue(name);
                if (value && value !== "" && value !== "normal") {
                  decls.push(name + ":" + value);
                }
              }
              if (decls.length > 0) {
                cloneEl.setAttribute("style", decls.join(";"));
              }

              var sourceChildren = sourceEl.children;
              var cloneChildren = cloneEl.children;
              for (var j = 0; j < sourceChildren.length; j++) {
                window.Portfolixir._inlineStyles(sourceChildren[j], cloneChildren[j]);
              }
            };

            window.Portfolixir.exportChart = function (button, format) {
              var frame = button.closest(".chart-frame") ||
                button.closest(".detail-pane").querySelector(".chart-frame");
              if (!frame) return;
              var svg = frame.querySelector("svg.security-chart");
              if (!svg) return;

              var clone = svg.cloneNode(true);
              clone.setAttribute("xmlns", "http://www.w3.org/2000/svg");

              // Paint the export the frame's colour, the ground the chart and
              // its halos sit on, so dark themes don't end up with
              // transparent (visually black) areas and a halo is no rim. The
              // body's colour was transparent under the page's gradient.
              var ground = window.getComputedStyle(frame).backgroundColor || "#ffffff";

              // Pin the rendered dimensions so the export keeps its on-screen
              // size and isn't reflowed by the consumer.
              var rect = svg.getBoundingClientRect();
              var exportW = Math.max(640, Math.floor(rect.width || 960));
              var exportH = Math.max(240, Math.floor(rect.height || 320));

              // J5 A, rule ②, for the file: the labels are sized by the
              // frame's --chart-upx, the screen's viewBox units per pixel.
              // While the styles are baked in, the frame carries the
              // export's own scale, measured as the hook measures it, so a
              // label is 9 px in a 640 px file exported from a 390 px phone
              // and not the phone's 24.7 units; then the frame's value goes
              // back.
              var viewBox = svg.viewBox && svg.viewBox.baseVal;
              var view = {
                width: (viewBox && viewBox.width) || 960,
                height: (viewBox && viewBox.height) || 320
              };
              var exportUpx = Math.max(view.width / exportW, view.height / exportH);
              var frameUpx = frame.style.getPropertyValue("--chart-upx");
              frame.style.setProperty("--chart-upx", exportUpx.toFixed(4));

              // Bake the on-screen computed styles into the clone — without
              // this the exported SVG opens as a black-and-white skeleton
              // because none of our chart styling lives inline.
              try {
                window.Portfolixir._inlineStyles(svg, clone);
              } finally {
                if (frameUpx) {
                  frame.style.setProperty("--chart-upx", frameUpx);
                } else {
                  frame.style.removeProperty("--chart-upx");
                }
              }

              // After the inlining, which rewrites the root's style.
              clone.style.setProperty("background", ground);
              clone.setAttribute("width", exportW);
              clone.setAttribute("height", exportH);

              var serializer = new XMLSerializer();
              var source = '<?xml version="1.0" encoding="UTF-8"?>\n' + serializer.serializeToString(clone);

              if (format === "svg") {
                var blob = new Blob([source], { type: "image/svg+xml;charset=utf-8" });
                var url = URL.createObjectURL(blob);
                window.Portfolixir._download(url, "chart.svg");
                setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
                return;
              }

              var img = new Image();
              var encoded = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(source);
              img.onload = function () {
                var canvas = document.createElement("canvas");
                canvas.width = exportW;
                canvas.height = exportH;
                var ctx = canvas.getContext("2d");
                ctx.fillStyle = ground;
                ctx.fillRect(0, 0, canvas.width, canvas.height);
                ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
                canvas.toBlob(function (blob) {
                  if (!blob) return;
                  var url = URL.createObjectURL(blob);
                  window.Portfolixir._download(url, "chart.png");
                  setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
                }, "image/png");
              };
              img.src = encoded;
            };

            window.Portfolixir._download = function (url, filename) {
              var a = document.createElement("a");
              a.href = url;
              a.download = filename;
              document.body.appendChild(a);
              a.click();
              document.body.removeChild(a);
            };

            Hooks.ColumnPrefs = {
              mounted: function () {
                var key = this.el.dataset.storageKey || "securities.columns";
                var restoreEvent = this.el.dataset.restoreEvent || "set_columns";
                var raw = null;
                try { raw = window.localStorage && window.localStorage.getItem(key); } catch (_) {}

                if (raw) {
                  try {
                    var stored = JSON.parse(raw);
                    if (Array.isArray(stored) && stored.length > 0) {
                      this.pushEvent(restoreEvent, { columns: stored });
                    }
                  } catch (_) {}
                }

                // handleEvent listens page-wide, so on a page with more than
                // one picked table (#732: transactions) the payload names its
                // storage key and each hook stores only its own set. A
                // payload without a key keeps the pre-#732 behavior.
                this.handleEvent("column-prefs-changed", function (payload) {
                  if (payload && payload.key && payload.key !== key) { return; }
                  try {
                    if (window.localStorage && payload && Array.isArray(payload.columns)) {
                      window.localStorage.setItem(key, JSON.stringify(payload.columns));
                    }
                  } catch (_) {}
                });
              }
            };

            // A page's period, remembered per browser under the key its
            // element names (#1432, plan amendment D-A1), with ColumnPrefs'
            // storage rules: every read and write in try/catch, so blocked
            // or absent storage leaves the page at its own period and breaks
            // nothing. On an address that names no period the kept one is
            // asked for (the server validates it as any arrival); each pick
            // is kept as its address pairs. Nothing of it is stored on the
            // server.
            Hooks.PeriodMemory = {
              mounted: function () {
                var key = this.el.dataset.storageKey;

                if (this.el.dataset.addressed !== "true") {
                  var raw = null;
                  try { raw = window.localStorage && window.localStorage.getItem(key); } catch (_) {}

                  if (raw) {
                    try {
                      var stored = JSON.parse(raw);
                      if (stored && typeof stored === "object" && !Array.isArray(stored)) {
                        this.pushEvent("restore_period", stored);
                      }
                    } catch (_) {}
                  }
                }

                this.handleEvent("period-memory", function (payload) {
                  try {
                    if (window.localStorage && payload && payload.period && typeof payload.period === "object") {
                      window.localStorage.setItem(key, JSON.stringify(payload.period));
                    }
                  } catch (_) {}
                });
              }
            };

            Hooks.SecuritySplitPane = {
              mounted: function () {
                this.workspace = this.el.closest("#securities-workspace");
                this.target = document.getElementById(this.el.dataset.target || "securities-list-pane");
                this.key = this.el.dataset.storageKey || "securities.detailSplitHeight";
                this.min = parseInt(this.el.dataset.minHeight || "220", 10);
                this.max = parseInt(this.el.dataset.maxHeight || "720", 10);
                this.drag = null;

                var stored = null;
                try { stored = window.localStorage && window.localStorage.getItem(this.key); } catch (_) {}
                if (stored) {
                  this.applyHeight(parseInt(stored, 10), false);
                } else if (this.target) {
                  this.applyHeight(this.target.getBoundingClientRect().height || 360, false);
                }

                var self = this;
                this.onPointerDown = function (event) { self.startDrag(event); };
                this.onPointerMove = function (event) { self.moveDrag(event); };
                this.onPointerUp = function (event) { self.endDrag(event); };
                this.onKeyDown = function (event) { self.handleKey(event); };

                this.el.addEventListener("pointerdown", this.onPointerDown);
                this.el.addEventListener("keydown", this.onKeyDown);
              },
              destroyed: function () {
                this.el.removeEventListener("pointerdown", this.onPointerDown);
                this.el.removeEventListener("keydown", this.onKeyDown);
                window.removeEventListener("pointermove", this.onPointerMove);
                window.removeEventListener("pointerup", this.onPointerUp);
              },
              startDrag: function (event) {
                if (!this.target) return;
                event.preventDefault();
                this.drag = {
                  y: event.clientY,
                  height: this.target.getBoundingClientRect().height || 360
                };
                window.addEventListener("pointermove", this.onPointerMove);
                window.addEventListener("pointerup", this.onPointerUp);
              },
              moveDrag: function (event) {
                if (!this.drag) return;
                this.applyHeight(this.drag.height + (event.clientY - this.drag.y), true);
              },
              endDrag: function () {
                this.drag = null;
                window.removeEventListener("pointermove", this.onPointerMove);
                window.removeEventListener("pointerup", this.onPointerUp);
              },
              handleKey: function (event) {
                if (!this.target) return;
                var current = this.target.getBoundingClientRect().height || 360;
                var next = current;

                if (event.key === "ArrowUp") next = current - 24;
                else if (event.key === "ArrowDown") next = current + 24;
                else if (event.key === "Home") next = this.min;
                else if (event.key === "End") next = this.max;
                else return;

                event.preventDefault();
                this.applyHeight(next, true);
              },
              applyHeight: function (height, persist) {
                if (!this.workspace || !Number.isFinite(height)) return;
                var clamped = Math.max(this.min, Math.min(this.max, Math.round(height)));
                this.workspace.style.setProperty("--securities-list-height", clamped + "px");
                this.el.setAttribute("aria-valuenow", String(clamped));

                if (persist) {
                  try {
                    if (window.localStorage) window.localStorage.setItem(this.key, String(clamped));
                  } catch (_) {}
                }
              }
            };

            // The detail pane's tab row (issue 837, plan D-3, pick E4-A): the
            // keyboard half of the tablist pattern. The server renders the
            // roving tabindex (0 on the selected tab, -1 on the rest); this
            // hook moves focus along the row with Arrow Left/Right (wrapping)
            // and Home/End, and activates the focused tab, so the tab stop and
            // the selection never disagree after the patch.
            //
            // And AreaTabs' mount half (#1033, Sprint 18 U5, board
            // ux-design-2026-10-02/07-phone-390 H7.2; DESIGN.md -> D6, "the
            // active tab is in view on arrival"). The selected tab is in the
            // URL, so a reload, back or forward, a shared link or the
            // Overview's "Faellig" rows (?tab=events) arrived on a row resting
            // at scrollLeft 0 with the tab off-screen. On mount the selected
            // tab is scrolled into the row's view (the row, never the page),
            // to the last tab start at or before its centring target at which
            // it is whole; the row's end is a tab boundary
            // (--detail-tabs-tail); the edges it rests on are marked, so the
            // fades follow them. After a patch the inset, the rest and the
            // marks are restored, and a selection the server changed is
            // revealed; a tapped tab is already in view and scrolls nothing.
            // The arithmetic is AreaTabs', copied rather than shared so that
            // hook keeps its tested form.
            Hooks.DetailTabs = {
              mounted: function () {
                var self = this;
                this.onKeydown = function (e) { self.keydown(e); };
                this.el.addEventListener("keydown", this.onKeydown);

                this.lastLeft = 0;
                this.onScroll = function () {
                  self.lastLeft = self.el.scrollLeft;
                  self.markEdges();
                };
                this.onResize = function () {
                  self.fitTail();
                  self.markEdges();
                };
                this.el.addEventListener("scroll", this.onScroll, { passive: true });
                window.addEventListener("resize", this.onResize);
                this.fitTail();
                this.reveal();
                this.markEdges();
              },
              updated: function () {
                var nav = this.el;
                var left = this.lastLeft;
                var clamped = left > nav.scrollLeft + 1 &&
                  nav.scrollLeft + nav.clientWidth >= nav.scrollWidth - 2;

                this.fitTail();
                if (clamped) nav.scrollLeft = left;
                if (!this.selectedWhole()) this.reveal();
                this.markEdges();
              },
              destroyed: function () {
                this.el.removeEventListener("keydown", this.onKeydown);
                this.el.removeEventListener("scroll", this.onScroll);
                window.removeEventListener("resize", this.onResize);
              },
              tabStarts: function () {
                var nav = this.el;
                var origin = nav.getBoundingClientRect().left - nav.scrollLeft;
                return Array.prototype.map.call(nav.querySelectorAll(".detail-pane-tab"), function (tab) {
                  var rect = tab.getBoundingClientRect();
                  return { left: rect.left - origin, width: rect.width };
                });
              },
              fitTail: function () {
                var nav = this.el;
                var inset = parseFloat(window.getComputedStyle(nav).paddingInlineEnd) || 0;
                var max = nav.scrollWidth - inset - nav.clientWidth;
                var tail = 0;

                if (max > 0) {
                  var next = this.tabStarts().find(function (tab) { return tab.left >= max - 0.5; });
                  if (next) tail = Math.ceil(next.left - max);
                }

                nav.style.setProperty("--detail-tabs-tail", tail + "px");
              },
              restingLeft: function (index) {
                var width = this.el.clientWidth;
                var tabs = this.tabStarts();
                var active = tabs[index];
                var target = active.left - (width - active.width) / 2;
                var whole = function (tab) {
                  return tab.left <= active.left + 0.5 &&
                    active.left + active.width <= tab.left + width + 0.5;
                };
                var fits = tabs.filter(whole);
                var before = fits.filter(function (tab) { return tab.left <= target; }).pop();
                var after = fits.find(function (tab) { return tab.left > target; });
                var rest = before || after;

                return rest ? Math.max(0, rest.left) : 0;
              },
              selectedWhole: function () {
                var tab = this.el.querySelector('[aria-selected="true"]');
                if (!tab) return true;
                var row = this.el.getBoundingClientRect();
                var rect = tab.getBoundingClientRect();
                return rect.left >= row.left - 0.5 && rect.right <= row.right + 0.5;
              },
              reveal: function () {
                var nav = this.el;
                var tab = nav.querySelector('[aria-selected="true"]');
                if (!tab || nav.scrollWidth <= nav.clientWidth) return;

                var index = Array.prototype.indexOf.call(nav.querySelectorAll(".detail-pane-tab"), tab);
                if (index < 0) return;
                var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

                nav.scrollTo({ left: this.restingLeft(index), behavior: reduce ? "auto" : "smooth" });
              },
              markEdges: function () {
                var nav = this.el;
                var slack = 2;
                var atStart = nav.scrollLeft <= slack;
                var atEnd = nav.scrollLeft + nav.clientWidth >= nav.scrollWidth - slack;

                nav.toggleAttribute("data-scroll-start", atStart);
                nav.toggleAttribute("data-scroll-end", atEnd);
              },
              keydown: function (e) {
                var tabs = Array.prototype.slice.call(
                  this.el.querySelectorAll('[role="tab"]')
                );
                var index = tabs.indexOf(e.target);
                if (index < 0 || tabs.length === 0) return;

                var next;
                if (e.key === "ArrowRight") next = (index + 1) % tabs.length;
                else if (e.key === "ArrowLeft") next = (index - 1 + tabs.length) % tabs.length;
                else if (e.key === "Home") next = 0;
                else if (e.key === "End") next = tabs.length - 1;
                else return;

                e.preventDefault();
                var target = tabs[next];
                target.focus();
                if (target.getAttribute("aria-selected") !== "true") target.click();
              }
            };

            // The area tab row (#857): on a phone the row overflows, and it
            // opened at scrollLeft 0 on every page, so on Risk, Tax or
            // Snapshots the tab the operator was on sat off-screen. On mount
            // the aria-current tab is scrolled into the row's view — the row
            // only, never the page, which is why this is a scrollTo on the nav
            // and not a scrollIntoView. No animation under
            // prefers-reduced-motion. The hook also marks which edges the row
            // rests on, so the stylesheet can fade exactly the edges that have
            // tabs beyond them (board 04): otherwise the repair only moves the
            // active tab under the right-edge mask.
            //
            // The row's end is a tab boundary (#876, pick G10 = A of board
            // ux-design-2026-09-24/10-area-tab-end). The browser clamps a
            // centring target past the row's maximum scroll, and the maximum
            // scroll lay mid-tab, so Tax and Risk came to rest with a fragment
            // of "Cashflow" under the left fade. When the row overflows, the
            // hook gives it a trailing inset (--area-tabs-tail, read by
            // app.css) as wide as the distance from its maximum scroll to the
            // next tab start, and the active tab comes to rest on a tab
            // start — never on the raw centring target.
            Hooks.AreaTabs = {
              mounted: function () {
                var self = this;
                this.lastLeft = 0;
                this.onScroll = function () {
                  self.lastLeft = self.el.scrollLeft;
                  self.markEdges();
                };
                this.onResize = function () {
                  self.fitTail();
                  self.markEdges();
                };
                this.el.addEventListener("scroll", this.onScroll, { passive: true });
                window.addEventListener("resize", this.onResize);
                this.fitTail();
                this.reveal();
                this.markEdges();
              },
              // A patch may drop what the hook wrote on the row: the inset and
              // the edge marks are restored, and a rest the browser clamped to
              // the row's end while the inset was gone is put back.
              updated: function () {
                var nav = this.el;
                var left = this.lastLeft;
                var clamped = left > nav.scrollLeft + 1 &&
                  nav.scrollLeft + nav.clientWidth >= nav.scrollWidth - 2;

                this.fitTail();
                if (clamped) nav.scrollLeft = left;
                this.markEdges();
              },
              destroyed: function () {
                window.removeEventListener("resize", this.onResize);
              },
              tabStarts: function () {
                var nav = this.el;
                var origin = nav.getBoundingClientRect().left - nav.scrollLeft;
                return Array.prototype.map.call(nav.querySelectorAll(".area-tab"), function (tab) {
                  var rect = tab.getBoundingClientRect();
                  return { left: rect.left - origin, width: rect.width };
                });
              },
              // Measured against the row without the inset it carries now, so
              // re-measuring never shrinks the scroll range under the current
              // rest. Rounded up, so the maximum scroll reaches the tab start.
              fitTail: function () {
                var nav = this.el;
                var inset = parseFloat(window.getComputedStyle(nav).paddingInlineEnd) || 0;
                var max = nav.scrollWidth - inset - nav.clientWidth;
                var tail = 0;

                if (max > 0) {
                  var next = this.tabStarts().find(function (tab) { return tab.left >= max - 0.5; });
                  if (next) tail = Math.ceil(next.left - max);
                }

                nav.style.setProperty("--area-tabs-tail", tail + "px");
              },
              // The last tab start at or before the centring target at which
              // the active tab is whole; else the first one after it.
              restingLeft: function (index) {
                var width = this.el.clientWidth;
                var tabs = this.tabStarts();
                var active = tabs[index];
                var target = active.left - (width - active.width) / 2;
                var whole = function (tab) {
                  return tab.left <= active.left + 0.5 &&
                    active.left + active.width <= tab.left + width + 0.5;
                };
                var fits = tabs.filter(whole);
                var before = fits.filter(function (tab) { return tab.left <= target; }).pop();
                var after = fits.find(function (tab) { return tab.left > target; });
                var rest = before || after;

                return rest ? Math.max(0, rest.left) : 0;
              },
              reveal: function () {
                var nav = this.el;
                var tab = nav.querySelector('[aria-current="page"]');
                if (!tab || nav.scrollWidth <= nav.clientWidth) return;

                var index = Array.prototype.indexOf.call(nav.querySelectorAll(".area-tab"), tab);
                if (index < 0) return;
                var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

                nav.scrollTo({ left: this.restingLeft(index), behavior: reduce ? "auto" : "smooth" });
              },
              markEdges: function () {
                var nav = this.el;
                var slack = 2;
                var atStart = nav.scrollLeft <= slack;
                var atEnd = nav.scrollLeft + nav.clientWidth >= nav.scrollWidth - slack;

                nav.toggleAttribute("data-scroll-start", atStart);
                nav.toggleAttribute("data-scroll-end", atEnd);
              }
            };

            // Every row menu mounts this hook (role="menu" with data-trigger
            // naming its kebab), so the keyboard pattern lives here once
            // (#858, WAI-ARIA menu): opening focuses the first enabled item;
            // ArrowDown/ArrowUp walk the enabled items and wrap, Home/End
            // jump; Tab closes through the same close_row_menu event that
            // Escape and click-away send, onto the kebab. When
            // the menu goes away while it held the focus and nothing else
            // took it — Escape, or an item that only closed the menu — the
            // focus returns to the kebab, instead of falling to the page.
            Hooks.PositionedMenu = {
              mounted: function () {
                // The control that opened the menu: the phone rows open it
                // from their own kebab, while data-trigger names the desktop
                // one, hidden below 720 px.
                this.opener = document.activeElement;
                this.reposition();

                var self = this;
                this.onWindow = function () { self.reposition(); };
                window.addEventListener("resize", this.onWindow);
                window.addEventListener("scroll", this.onWindow, true);

                this.onKey = function (event) { self.navigate(event); };
                this.el.addEventListener("keydown", this.onKey);

                var first = this.items()[0];
                if (first) first.focus();
              },
              updated: function () {
                this.reposition();
              },
              destroyed: function () {
                window.removeEventListener("resize", this.onWindow);
                window.removeEventListener("scroll", this.onWindow, true);

                var active = document.activeElement;
                if (!active || active === document.body || !active.isConnected) {
                  this.focusTrigger();
                }
              },
              focusTrigger: function () {
                var opener = this.opener;
                if (opener && opener !== document.body && opener.isConnected && opener.offsetParent !== null) {
                  opener.focus();
                  return;
                }

                var id = this.el.dataset.trigger;
                var trigger = id && document.getElementById(id);
                if (trigger) trigger.focus();
              },
              items: function () {
                return Array.prototype.slice.call(
                  this.el.querySelectorAll('[role="menuitem"]:not([disabled])')
                );
              },
              navigate: function (event) {
                var items = this.items();
                if (items.length === 0) return;

                var index = items.indexOf(document.activeElement);
                var next = null;

                switch (event.key) {
                  case "ArrowDown":
                    next = items[(index + 1) % items.length];
                    break;
                  case "ArrowUp":
                    next = items[index <= 0 ? items.length - 1 : index - 1];
                    break;
                  case "Home":
                    next = items[0];
                    break;
                  case "End":
                    next = items[items.length - 1];
                    break;
                  case "Tab":
                    // The menus render after their table (so the popover is
                    // never clipped), which makes the browser's own next stop
                    // the first control past the whole list. Tab therefore
                    // closes onto the kebab, and the next Tab moves on from
                    // the row the operator was in.
                    event.preventDefault();
                    this.focusTrigger();
                    this.pushEvent("close_row_menu", {});
                    return;
                  default:
                    return;
                }

                event.preventDefault();
                next.focus();
              },
              reposition: function () {
                if (window.matchMedia("(max-width: 720px)").matches) {
                  // Mobile bottom sheet uses CSS, no positioning needed
                  this.el.style.top = "";
                  this.el.style.left = "";
                  this.el.style.right = "";
                  this.el.style.maxHeight = "";
                  return;
                }

                var triggerId = this.el.dataset.trigger;
                var trigger = triggerId && document.getElementById(triggerId);
                if (!trigger) return;

                var rect = trigger.getBoundingClientRect();
                // The menu's own height, not the cap a previous call set.
                this.el.style.maxHeight = "";
                var menuWidth = this.el.offsetWidth || 220;
                var menuHeight = this.el.offsetHeight || 320;
                var pad = 8;
                var gap = 4;

                var top;
                var left = rect.right - menuWidth;

                if (left < pad) left = pad;
                if (left + menuWidth + pad > window.innerWidth) {
                  left = window.innerWidth - menuWidth - pad;
                }

                // Below the kebab when the menu fits there, above when it
                // fits there; otherwise on the roomier side, capped to that
                // room and scrolling, never over the kebab that opened it
                // (the touch items made a menu taller than a landscape
                // phone; the review of Sprint 19 U5).
                var below = window.innerHeight - rect.bottom - gap - pad;
                var above = rect.top - gap - pad;
                if (menuHeight <= below) {
                  top = rect.bottom + gap;
                } else if (menuHeight <= above) {
                  top = rect.top - gap - menuHeight;
                } else {
                  var room = Math.max(below, above);
                  this.el.style.maxHeight = room + "px";
                  top = below >= above ? rect.bottom + gap : rect.top - gap - room;
                }

                this.el.style.top = top + "px";
                this.el.style.left = left + "px";
                this.el.style.right = "auto";
              }
            };

            Hooks.ChartCrosshair = {
              mounted: function () {
                this.payload = this.readPayload();
                this.svg = this.el.querySelector("svg.security-chart");

                if (!this.svg) {
                  return;
                }

                this.crosshair = document.createElement("div");
                this.crosshair.className = "chart-crosshair";
                this.crosshair.hidden = true;
                this.el.appendChild(this.crosshair);

                this.tooltip = document.createElement("div");
                this.tooltip.className = "chart-tooltip";
                this.tooltip.hidden = true;
                this.tooltip.setAttribute("role", "status");
                this.el.appendChild(this.tooltip);

                this.zoomRect = document.createElement("div");
                this.zoomRect.className = "chart-zoom-rect";
                this.zoomRect.hidden = true;
                this.el.appendChild(this.zoomRect);

                this.zoom = null;

                var self = this;
                this.onMove = function (event) { self.handleMove(event); };
                this.onLeave = function () { self.hide(); };
                this.onDown = function (event) { self.beginZoom(event); };
                this.onUp = function (event) { self.endZoom(event); };
                this.onCancel = function (event) { self.cancelZoom(); self.hide(); };
                this.onDbl = function () { self.resetZoom(); };

                this.svg.addEventListener("pointermove", this.onMove);
                this.svg.addEventListener("pointerdown", this.onDown);
                this.svg.addEventListener("pointerup", this.onUp);
                this.svg.addEventListener("pointerleave", this.onLeave);
                this.svg.addEventListener("pointercancel", this.onCancel);
                this.svg.addEventListener("lostpointercapture", this.onCancel);
                this.svg.addEventListener("dblclick", this.onDbl);

                // Board 05, pick J5 A, rule ② (issue 1088): the axis labels
                // are 9 CSS px at every chart width. The frame carries the
                // viewBox units per CSS pixel, kept current as the chart
                // resizes; the stylesheet multiplies the label by it.
                this.writeScale();
                if (window.ResizeObserver) {
                  this.onResize = function () { self.writeScale(); };
                  this.resizeObserver = new ResizeObserver(this.onResize);
                  this.resizeObserver.observe(this.svg);
                }
                // A web font that lands later changes the labels' width.
                if (document.fonts && document.fonts.ready) {
                  document.fonts.ready.then(function () { self.writeScale(); });
                }
              },
              updated: function () {
                this.payload = this.readPayload();
                this.hide();
                // A patch rewrites the frame's attributes; the scale goes
                // back on at once.
                this.writeScale();
              },
              // The meet viewBox scales by the narrower of its two fits, so
              // the units per pixel are the larger of the two ratios. A chart
              // with no box (a hidden tab) keeps the last factor, or none.
              writeScale: function () {
                if (!this.svg) return;
                var rect = this.svg.getBoundingClientRect();
                if (rect.width === 0 || rect.height === 0) return;
                var view = (this.payload && this.payload.view) || { width: 960, height: 320 };
                var upx = Math.max(view.width / rect.width, view.height / rect.height);
                this.el.style.setProperty("--chart-upx", upx.toFixed(4));
                this.placeAxis(rect, upx);
                this.placeLabels(upx);
              },
              // J5 A, rule ③ (the U3 review): the values move inside the plot
              // on a chart at most 760 px wide, or when the widest value is
              // wider than its gutter — the value's x in viewBox units, in
              // CSS pixels at this scale. The labels are measured after the
              // scale is written, at their 9 px. A chart with a wider gutter
              // names its own width in `data-axis-inside-below` (#1366,
              // board ux-design-2026-11-15-sprint30/02 ②: the stack, 492).
              placeAxis: function (rect, upx) {
                var labels = this.svg.querySelectorAll(".chart-axis-labels .chart-axis-y");
                if (labels.length === 0) return;
                var widest = 0;
                for (var i = 0; i < labels.length; i++) {
                  widest = Math.max(widest, labels[i].getBoundingClientRect().width);
                }
                var gutter = parseFloat(labels[0].getAttribute("x")) / upx;
                var below = parseFloat(this.el.getAttribute("data-axis-inside-below"));
                if (isNaN(below)) below = 760;
                if (rect.width <= below || widest > gutter) {
                  this.el.setAttribute("data-axis-inside", "");
                } else {
                  this.el.removeAttribute("data-axis-inside");
                }
              },
              // Sprint 46, Lane C (#1358): a cycle's labels keep their 9 px at
              // every width, so how much of the plot one takes is known here
              // alone. Each goes to the cheapest free place by what it names:
              // inside the plot, clear of the axis' texts and of the labels
              // before it, and rather off the course, the cones and the marks.
              // Where it has no room it gives up its last lines and then its
              // place: the tables under the chart hold every figure. On a phone
              // a band's figures stand under its name. All in viewBox units, `u`
              // of them to a CSS pixel.
              placeLabels: function (u) {
                var svg = this.svg;
                var all = function (selector) { return Array.prototype.slice.call(svg.querySelectorAll(selector)); };
                var nodes = all("text.cycle-label");
                var axes = svg.querySelector(".chart-axes");
                var matrix = svg.getScreenCTM();
                if (nodes.length === 0 || !axes || !matrix) return;
                var LINE = 10.8 * u;
                var UP = 7.5 * u;
                var number = function (node, name) { return parseFloat(node.getAttribute(name)); };
                var box = function (node) {
                  var r = node.getBoundingClientRect();
                  return { l: (r.left - matrix.e) / matrix.a, r: (r.right - matrix.e) / matrix.a, t: (r.top - matrix.f) / matrix.d, b: (r.bottom - matrix.f) / matrix.d };
                };
                var over = function (a, b, x, y) { return a.l < b.r + x && a.r > b.l - x && a.t < b.b + y && a.b > b.t - y; };
                var plot = axes.getBBox();
                var right = plot.x + plot.width;
                var foot = plot.y + plot.height;

                // Everything is measured before anything is written.
                var marks = all("path.cycle-top, path.cycle-low").map(box);
                var ends = nodes.filter(function (n) { return !n.hasAttribute("data-event") && /cycle-label--(top|low)( |$)/.test(n.getAttribute("class")); });
                var labels = nodes.map(function (node) {
                  var is = function (kind) { return node.classList.contains("cycle-label--" + kind); };
                  var parts = Array.prototype.slice.call(node.children);
                  var lines = parts.length > 0 ? parts : [node];
                  var widths = lines.map(function (line) { return line.getComputedTextLength(); });
                  var shown = widths.filter(function (width) { return width > 0; }).length;
                  var range = node.querySelector(".cycle-label__range");
                  var forms = [shown, 2, 1].filter(function (count, i, counts) { return count <= shown && counts.indexOf(count) === i; })
                    .map(function (count) { return { lines: count, rows: count, width: Math.max.apply(null, widths.slice(0, count)) }; });
                  if (range && shown === 1 && parts.length > 1) {
                    var figures = range.getComputedTextLength();
                    var gap = lines[0].getSubStringLength(lines[0].firstChild.length - 1, 1);
                    forms.unshift({ lines: 1, rows: 2, width: Math.max(widths[0] - figures - gap, figures), gap: gap });
                  }
                  return {
                    node: node, parts: parts, range: range, shown: shown, forms: forms, up: is("top"),
                    kind: is("today") ? 0 : is("band") ? 2 : is("halving") ? 3 : is("segment") ? 4 : 1,
                    mark: marks[ends.indexOf(node)]
                  };
                }).filter(function (label) { return label.shown > 0; });
                var taken = all(".chart-axis-labels text, .chart-axis-break").map(box);

                // What a label rather leaves seen, with the cost of covering it.
                var upright = function (n) { return { l: number(n, "x1"), r: number(n, "x1"), t: plot.y, b: foot }; };
                var soft = marks.map(function (b) { return [b, 4]; })
                  .concat(all("line.cycle-halving, line.cycle-today").map(function (n) { return [upright(n), 1]; }))
                  .concat(all(".note-pin circle").map(function (n) { return [box(n), 2]; }))
                  .concat(all(".tx-marker").map(function (n) { return [box(n), 0.5]; }));
                var courses = all("polyline.quote-line, polyline.cycle-aligned__line").map(function (line) {
                  return { points: Array.prototype.map.call(line.points, function (p) { return { x: p.x, y: p.y }; }), weight: line.matches(".cycle-aligned__line:not(.is-open)") ? 2 : 4 };
                });
                var courseAt = function (points, x) {
                  var low = 0;
                  var high = points.length - 1;
                  if (high < 1 || x < points[0].x || x > points[high].x) return null;
                  while (high - low > 1) {
                    var half = (low + high) >> 1;
                    if (points[half].x <= x) low = half; else high = half;
                  }
                  var a = points[low];
                  var b = points[high];
                  return a.y + ((b.y - a.y) * (x - a.x)) / (b.x - a.x || 1);
                };
                var cones = all(".cycle-cone__area");
                var bands = all("rect.cycle-band").map(function (n) {
                  return { l: number(n, "x"), r: number(n, "x") + number(n, "width"), t: number(n, "y"), b: number(n, "y") + number(n, "height") };
                });
                var share = function (at, test) {
                  var hit = 0;
                  for (var i = 0; i < 12; i++) if (test(at.l + ((i + 0.5) * (at.r - at.l)) / 12)) hit++;
                  return hit / 12;
                };
                var cost = function (at, kind) {
                  var sum = 0;
                  soft.forEach(function (s) { if (over(at, s[0], 0, 0)) sum += s[1]; });
                  courses.forEach(function (course) {
                    sum += course.weight * share(at, function (x) {
                      var y = courseAt(course.points, x);
                      return y !== null && y > at.t && y < at.b;
                    });
                  });
                  if (kind > 2 && bands.some(function (band) { return over(at, band, 0, 0); })) sum += 2;
                  if (kind === 2 || kind === 3) {
                    var point = svg.createSVGPoint();
                    sum += 2 * share(at, function (x) {
                      point.x = x;
                      return [at.t, (at.t + at.b) / 2, at.b].some(function (y) {
                        point.y = y;
                        return cones.some(function (cone) { return cone.isPointInFill(point); });
                      });
                    });
                  }
                  return sum;
                };

                // A place: the text's anchor, the top of its first line and how
                // far it is from the best one.
                var rows = function (x, anchor, top, step, count, far, away) {
                  var out = [];
                  for (var i = 0; i < count; i++) out.push({ x: x, anchor: anchor, top: top + i * step, far: far + i * (away === undefined ? Math.abs(step) / (14 * u) : away) });
                  return out;
                };
                var within = function (top, height) { return Math.min(top, foot - 2 * u - height); };
                var around = function (at, height, up) {
                  var middle = (at.l + at.r) / 2;
                  var beside = within((at.t + at.b - height) / 2, height);
                  var out = rows(at.r + 4 * u, "start", beside, 0, 1, 2).concat(rows(at.l - 4 * u, "end", beside, 0, 1, 2));
                  [[middle, "middle", 0], [Math.min(middle + 8 * u, right - 2 * u), "end", 0.5], [Math.max(middle - 8 * u, plot.x + 2 * u), "start", 0.5]].forEach(function (a) {
                    out = out.concat(
                      rows(a[0], a[1], at.t - 2 * u - height, -5 * u, 6, (up ? 0.5 : 3) + a[2]),
                      rows(a[0], a[1], at.b + 2 * u, 5 * u, 6, (up ? 3 : 0.5) + a[2])
                    );
                  });
                  return out;
                };
                // `gap`: the space that stands after a name on its own line.
                var besideBand = function (at, height, gap) {
                  var out = [];
                  var count = Math.ceil((at.b - at.t) / (2.5 * u)) + 2;
                  [[at.r + 4 * u, "start"], [at.l - 4 * u, "end"]].forEach(function (side) {
                    out = out.concat(rows(side[0], side[1], within(at.t, height), 2.5 * u, count, 1), rows(side[0], side[1], within(at.t, height), -2.5 * u, count, 1));
                  });
                  [[Math.min(at.r, right - 2 * u - gap), "end"], [at.l, "start"], [(at.l + at.r) / 2, "middle"]].forEach(function (side) {
                    out = out.concat(rows(side[0], side[1], at.b + 3 * u, 2.5 * u, 12, 1.5), rows(side[0], side[1], at.t - 3 * u - height, -2.5 * u, 12, 1.5));
                  });
                  return out;
                };
                // A halving's line runs the plot's height, so its name is at home
                // anywhere along it, best at the top.
                var alongHalving = function (x) {
                  var count = Math.ceil(plot.height / (6 * u));
                  return rows(x + 3 * u, "start", plot.y + 2 * u, 6 * u, count, 0.5, 0.03).concat(rows(x - 3 * u, "end", plot.y + 2 * u, 6 * u, count, 1, 0.03));
                };
                var onSegment = function (line, height) {
                  var x1 = number(line, "x1"), y1 = number(line, "y1"), x2 = number(line, "x2"), y2 = number(line, "y2");
                  var from = Math.max(x1, plot.x);
                  var to = Math.min(x2, right);
                  return [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8].reduce(function (out, part, i) {
                    var x = from + (to - from) * part;
                    var y = y1 + ((y2 - y1) * (x - x1)) / (x2 - x1 || 1);
                    return out.concat(rows(x, "middle", y - 2 * u - height, -5 * u, 2, 1 + i * 0.3), rows(x, "middle", y + 2 * u, 5 * u, 2, 1.2 + i * 0.3));
                  }, []);
                };
                var places = function (label, height, gap) {
                  var node = label.node;
                  var named = function (selector) { return svg.querySelector(selector); };
                  if (label.kind === 1 && label.mark) return around(label.mark, height, label.up);
                  if (label.kind === 2) {
                    var band = named("rect.cycle-band[data-event='" + node.getAttribute("data-event") + "']");
                    return band ? besideBand({ l: number(band, "x"), r: number(band, "x") + number(band, "width"), t: number(band, "y"), b: number(band, "y") + number(band, "height") }, height, gap) : [];
                  }
                  if (label.kind === 3) {
                    var halving = named("line.cycle-halving[data-date='" + node.getAttribute("data-halving") + "']");
                    return halving ? alongHalving(number(halving, "x1")) : [];
                  }
                  var segment = named("line.cycle-segment[data-line='" + node.getAttribute("data-line") + "'][data-from='" + node.getAttribute("data-from") + "']");
                  return segment ? onSegment(segment, height) : [];
                };

                var place = function (label) {
                  var node = label.node;
                  // „heute“ stands under its line, where the server set it.
                  if (label.kind === 0) return taken.push(box(node));
                  for (var f = 0; f < label.forms.length; f++) {
                    var form = label.forms[f];
                    var height = (form.rows - 1) * LINE + 9.5 * u;
                    var best = null;
                    places(label, height, form.gap || 0).forEach(function (spot) {
                      var left = spot.anchor === "end" ? spot.x - form.width : spot.anchor === "middle" ? spot.x - form.width / 2 : spot.x;
                      var at = { l: left, r: left + form.width, t: spot.top, b: spot.top + height };
                      if (at.l < plot.x + u || at.r > right - u || at.t < 0 || at.b > foot - u) return;
                      if (taken.some(function (b) { return over(at, b, 5 * u, u); })) return;
                      // A segment's figure goes before it covers a top or a low.
                      if (label.kind === 4 && marks.some(function (b) { return over(at, b, 0, 0); })) return;
                      var price = spot.far + cost(at, label.kind);
                      if (!best || price < best.price) best = { x: spot.x, anchor: spot.anchor, at: at, price: price, form: form };
                    });
                    if (!best) continue;
                    taken.push(best.at);
                    label.best = best;
                    return;
                  }
                };
                // In the order of what the reader needs first; of a kind the
                // newest first, so what has no room is a cycle long past.
                labels.reverse().sort(function (a, b) { return a.kind - b.kind; }).forEach(place);

                labels.forEach(function (label) {
                  var best = label.best;
                  if (label.kind === 0) return;
                  if (!best) return label.node.setAttribute("visibility", "hidden");
                  var x = best.x.toFixed(2);
                  label.node.removeAttribute("visibility");
                  label.node.setAttribute("x", x);
                  label.node.setAttribute("y", (best.at.t + UP).toFixed(2));
                  label.node.setAttribute("text-anchor", best.anchor);
                  label.parts.forEach(function (part, i) {
                    part.setAttribute("x", x);
                    if (i < best.form.lines || label.shown < label.parts.length) part.removeAttribute("visibility");
                    else part.setAttribute("visibility", "hidden");
                  });
                  if (!label.range) return;
                  if (!best.form.gap) {
                    label.range.removeAttribute("x");
                    label.range.removeAttribute("dy");
                    return;
                  }
                  // The space after the name is part of its line.
                  label.parts[0].setAttribute("x", (best.x + best.form.gap * (best.anchor === "end" ? 1 : best.anchor === "middle" ? 0.5 : 0)).toFixed(2));
                  label.range.setAttribute("x", x);
                  label.range.setAttribute("dy", "1.2em");
                });
              },
              destroyed: function () {
                if (this.resizeObserver) this.resizeObserver.disconnect();
                if (this.svg) {
                  this.svg.removeEventListener("pointermove", this.onMove);
                  this.svg.removeEventListener("pointerdown", this.onDown);
                  this.svg.removeEventListener("pointerup", this.onUp);
                  this.svg.removeEventListener("pointerleave", this.onLeave);
                  this.svg.removeEventListener("pointercancel", this.onCancel);
                  this.svg.removeEventListener("lostpointercapture", this.onCancel);
                  this.svg.removeEventListener("dblclick", this.onDbl);
                }
              },
              beginZoom: function (event) {
                if (!this.payload || !this.payload.points || this.payload.points.length < 2) return;
                this.zoom = { startX: event.clientX, pointerId: event.pointerId };
                // Capture the pointer so pointerup still fires on the SVG
                // even when the user drags outside and releases.
                if (event.pointerId != null && this.svg.setPointerCapture) {
                  try { this.svg.setPointerCapture(event.pointerId); } catch (_) {}
                }
              },
              cancelZoom: function () {
                if (!this.zoom) return;
                if (this.zoom.pointerId != null && this.svg.releasePointerCapture) {
                  try { this.svg.releasePointerCapture(this.zoom.pointerId); } catch (_) {}
                }
                this.zoom = null;
                this.zoomRect.hidden = true;
              },
              endZoom: function (event) {
                if (!this.zoom) return;
                var startX = this.zoom.startX;
                var endX = event.clientX;
                var pointerId = this.zoom.pointerId;
                this.zoom = null;
                this.zoomRect.hidden = true;
                if (pointerId != null && this.svg.releasePointerCapture) {
                  try { this.svg.releasePointerCapture(pointerId); } catch (_) {}
                }

                if (Math.abs(endX - startX) < 8) return;

                var svgRect = this.svg.getBoundingClientRect();
                var view = this.payload.view || { width: 960, height: 320 };
                var scale = view.width / svgRect.width;
                var a = (Math.min(startX, endX) - svgRect.left) * scale;
                var b = (Math.max(startX, endX) - svgRect.left) * scale;

                var fromIdx = this.nearestIndex(this.payload.points, a);
                var toIdx = this.nearestIndex(this.payload.points, b);
                if (fromIdx === toIdx) return;

                var fromIso = this.payload.points[fromIdx][0];
                var toIso = this.payload.points[toIdx][0];

                this.pushEvent("set_detail_custom_range", { from: fromIso, to: toIso });
              },
              resetZoom: function () {
                this.pushEvent("clear_detail_custom_range", {});
              },
              readPayload: function () {
                var node = this.el.querySelector("script[data-chart-payload]");
                if (!node) return { points: [], txs: [], view: { width: 960, height: 320 } };
                try {
                  return JSON.parse(node.textContent);
                } catch (_) {
                  return { points: [], txs: [], view: { width: 960, height: 320 } };
                }
              },
              handleMove: function (event) {
                var payload = this.payload;
                if (!payload || !payload.points || payload.points.length === 0) {
                  return;
                }

                var svgRect = this.svg.getBoundingClientRect();
                var frameRect = this.el.getBoundingClientRect();
                if (svgRect.width === 0 || svgRect.height === 0) return;
                var drawn = window.Portfolixir.drawnScale(this.el);

                if (this.zoom) {
                  var left = Math.min(this.zoom.startX, event.clientX) - frameRect.left;
                  var width = Math.abs(event.clientX - this.zoom.startX);
                  this.zoomRect.style.left = left / drawn + "px";
                  this.zoomRect.style.top = (svgRect.top - frameRect.top) / drawn + "px";
                  this.zoomRect.style.width = width / drawn + "px";
                  this.zoomRect.style.height = svgRect.height / drawn + "px";
                  this.zoomRect.hidden = false;
                }

                var view = payload.view || { width: 960, height: 320 };
                var pointerSvgX = (event.clientX - svgRect.left) * (view.width / svgRect.width);

                var idx = this.nearestIndex(payload.points, pointerSvgX);
                var point = payload.points[idx];
                // #1163: the display date the server sent (points[i][4]);
                // the ISO date at [0] stays for the zoom.
                var shownDate = point[4] || point[0];
                var close = point[1];
                var px = point[2];
                var py = point[3];

                var svgOffsetX = (svgRect.left - frameRect.left) / drawn;
                var svgOffsetY = (svgRect.top - frameRect.top) / drawn;
                var cssX = svgOffsetX + px * (svgRect.width / drawn / view.width);
                var cssY = svgOffsetY + py * (svgRect.height / drawn / view.height);

                this.crosshair.style.left = cssX + "px";
                this.crosshair.style.top = svgOffsetY + "px";
                this.crosshair.style.height = svgRect.height / drawn + "px";
                this.crosshair.hidden = false;

                var tx = this.transactionAt(payload.txs, px);
                // S28 N9: the research notes of the pin under the crosshair.
                var note = this.noteAt(payload.notes, px);
                this.renderTooltip(shownDate, close, tx, note);

                this.positionTooltip(cssX, cssY, frameRect.width / drawn);
              },
              nearestIndex: function (points, x) {
                var lo = 0;
                var hi = points.length - 1;
                while (lo < hi) {
                  var mid = (lo + hi) >> 1;
                  if (points[mid][2] < x) lo = mid + 1; else hi = mid;
                }
                if (lo > 0 && Math.abs(points[lo - 1][2] - x) < Math.abs(points[lo][2] - x)) {
                  return lo - 1;
                }
                return lo;
              },
              transactionAt: function (txs, x) {
                if (!txs || txs.length === 0) return null;
                for (var i = 0; i < txs.length; i++) {
                  if (Math.abs(txs[i].x - x) <= 3) return txs[i];
                }
                return null;
              },
              // S28 N9: a pin within half a day of the crosshair's point.
              noteAt: function (notes, x) {
                if (!notes || notes.length === 0) return null;
                for (var i = 0; i < notes.length; i++) {
                  if (Math.abs(notes[i].x - x) <= notes[i].tol) return notes[i];
                }
                return null;
              },
              renderTooltip: function (shownDate, close, tx, note) {
                // Built through the DOM API (#770): every value is text, never markup.
                var tooltip = this.tooltip;
                tooltip.textContent = "";
                var line = function (className, text) {
                  var node = document.createElement("div");
                  node.className = className;
                  window.Portfolixir.writeMaskedText(node, text);
                  tooltip.appendChild(node);
                };
                // #1163: every string is the server's display string in the
                // page's language, a price already with its unit; nothing
                // is appended here.
                line("chart-tooltip__date", String(shownDate));
                line("chart-tooltip__price", String(close));
                if (tx) {
                  line(
                    "chart-tooltip__tx chart-tooltip__tx--" + String(tx.type).replace(/[^a-z_]/g, ""),
                    String(tx.label)
                  );
                }
                // S28 N9: each note of the pin, its headline over „event
                // type · tone · date“, the server's words.
                if (note && note.lines) {
                  for (var n = 0; n < note.lines.length; n++) {
                    line("chart-tooltip__note", String(note.lines[n][0]));
                    line("chart-tooltip__note-meta", String(note.lines[n][1]));
                  }
                }
                tooltip.hidden = false;
              },
              positionTooltip: function (cssX, cssY, frameWidth) {
                var tipWidth = this.tooltip.offsetWidth || 120;
                var pad = 8;
                var x = cssX + 12;
                if (x + tipWidth + pad > frameWidth) {
                  x = cssX - tipWidth - 12;
                  if (x < pad) x = pad;
                }
                this.tooltip.style.left = x + "px";
                this.tooltip.style.top = Math.max(pad, cssY - 16) + "px";
              },
              hide: function () {
                if (this.crosshair) this.crosshair.hidden = true;
                if (this.tooltip) this.tooltip.hidden = true;
              }
            };

            // The stacked value chart (I23; the closing act's design critic,
            // D1): the shared chart's axis scale and placement, measured by
            // ChartCrosshair's own writeScale and placeAxis, without its
            // crosshair, tooltip or zoom. The stack's viewBox is the shared
            // 960 x 320, the measurement's default without a payload.
            Hooks.ChartScale = {
              mounted: function () {
                var self = this;
                this.svg = this.el.querySelector("svg");
                this.payload = null;
                this.writeScale();
                if (window.ResizeObserver) {
                  this.resizeObserver = new ResizeObserver(function () { self.writeScale(); });
                  this.resizeObserver.observe(this.el);
                }
                if (document.fonts && document.fonts.ready) {
                  document.fonts.ready.then(function () { self.writeScale(); });
                }
              },
              updated: function () {
                this.svg = this.el.querySelector("svg");
                this.writeScale();
              },
              writeScale: function () {
                Hooks.ChartCrosshair.writeScale.call(this);
              },
              placeAxis: function (rect, upx) {
                Hooks.ChartCrosshair.placeAxis.call(this, rect, upx);
              },
              placeLabels: function (upx) {
                Hooks.ChartCrosshair.placeLabels.call(this, upx);
              },
              destroyed: function () {
                if (this.resizeObserver) this.resizeObserver.disconnect();
              }
            };

            // Sprint 46 C5 (board ux-design-2027-01-01-sprint46/01 ⑨): what a
            // plot names, it names where it stands. The server draws each name
            // unseen with its forms, the longest first, the place it belongs to
            // (`data-box`, in per cent of the plot) and the sides it may stand
            // at. This gives each name, in their order, a form that stands whole
            // at one of its sides: inside the plot, CLEAR px from
            // every upright rule, box, other name, the dot and the course, and
            // over no hairline, past which it moves where that is near. Where no
            // form has the room the name stays unseen; the caller's text beside
            // the plot says it. The boxes' names go together: where one has room
            // for its shortest form alone, each takes its shortest. Again when the plot or a name changes its size (a
            // font come late) and after each patch.
            Hooks.PlotNames = {
              CLEAR: 6,
              mounted: function () {
                var self = this;
                if (window.ResizeObserver) this.resizeObserver = new ResizeObserver(function () { self.fit(); });
                this.fit();
              },
              updated: function () {
                this.fit();
              },
              destroyed: function () {
                if (this.resizeObserver) this.resizeObserver.disconnect();
              },
              // The course's corners in px from the plot's corner.
              course: function (figure, area, drawn) {
                var path = figure.querySelector("[data-role='plot-course']");
                var svg = figure.querySelector("svg");
                var matrix = svg && svg.getScreenCTM ? svg.getScreenCTM() : null;
                if (!path || !matrix) return [];
                var numbers = (path.getAttribute("d") || "").match(/-?[0-9.]+/g) || [];
                var points = [];
                for (var i = 0; i + 1 < numbers.length; i += 2) {
                  points.push({ x: (matrix.a * parseFloat(numbers[i]) + matrix.e) / drawn - area.left, y: (matrix.d * parseFloat(numbers[i + 1]) + matrix.f) / drawn - area.top });
                }
                return points;
              },
              // Where a name of `w` by `h` px begins at a side of its place.
              at: function (side, box, w, h, area) {
                var c = this.CLEAR;
                var middle = Math.min(Math.max((box.left + box.right - w) / 2, 0), area.width - w);
                switch (side) {
                  case "below": return { x: middle, y: box.bottom + c / 2 };
                  case "above": return { x: middle, y: box.top - c / 2 - h };
                  case "left": return { x: box.left - c - w, y: (box.top + box.bottom - h) / 2 };
                  case "left-top": return { x: box.left - c - w, y: 0 };
                  case "right-top": return { x: box.right + c, y: 0 };
                  case "left-foot": return { x: box.left - c - w, y: area.height - h };
                  case "right-foot": return { x: box.right + c, y: area.height - h };
                  default: return { x: box.right + c, y: (box.top + box.bottom - h) / 2 };
                }
              },
              fit: function () {
                var figure = this.el.closest(".chart-plot");
                var names = this.el.querySelectorAll(".chart-plot__name");
                if (!figure || names.length === 0) return;
                var c = this.CLEAR;
                // Every length below is the plot's own px, so the names stand in
                // the small stage of „Widget hinzufügen“ as on the dashboard.
                var drawn = window.Portfolixir.drawnScale(this.el);
                var own = function (node) {
                  var r = node.getBoundingClientRect();
                  return {
                    left: r.left / drawn, right: r.right / drawn, top: r.top / drawn, bottom: r.bottom / drawn,
                    width: r.width / drawn, height: r.height / drawn
                  };
                };
                var area = own(this.el);
                var inArea = function (node) {
                  var r = own(node);
                  return { left: r.left - area.left, right: r.right - area.left, top: r.top - area.top, bottom: r.bottom - area.top };
                };
                var all = function (selector) { return Array.prototype.map.call(figure.querySelectorAll(selector), inArea); };
                var course = this.course(figure, area, drawn);
                var hairlines = all(".chart-plot__rule").map(function (r) { return r.top; });
                var marks = all(".chart-plot__mark");
                var boxes = all(".chart-plot__box");
                var dots = all(".chart-plot__dot");
                var placed = [];
                var near = function (r, o, dx, dy) {
                  return o.left < r.right + dx && o.right > r.left - dx && o.top < r.bottom + dy && o.bottom > r.top - dy;
                };
                var onCourse = function (r) {
                  for (var i = 0; i + 1 < course.length; i++) {
                    var a = course[i];
                    var b = course[i + 1];
                    var steps = Math.max(1, Math.ceil(Math.max(Math.abs(b.x - a.x), Math.abs(b.y - a.y)) / 2));
                    for (var s = 0; s <= steps; s++) {
                      var x = a.x + ((b.x - a.x) * s) / steps;
                      var y = a.y + ((b.y - a.y) * s) / steps;
                      if (x > r.left - c && x < r.right + c && y > r.top - 2 && y < r.bottom + 2) return true;
                    }
                  }
                  return false;
                };
                var free = function (r, of) {
                  return r.left >= -0.5 && r.top >= -0.5 && r.right <= area.width + 0.5 && r.bottom <= area.height + 0.5 &&
                    !hairlines.some(function (y) { return y > r.top - 1 && y < r.bottom + 1; }) &&
                    !marks.some(function (o) { return near(r, o, c - 1, 0); }) &&
                    !boxes.some(function (o) { return near(r, o, c - 1, 2); }) &&
                    !(of === "last" ? [] : dots).some(function (o) { return near(r, o, c, 2); }) &&
                    !placed.some(function (o) { return near(r, o, c, 2); }) &&
                    !onCourse(r);
                };
                var self = this;
                // Sets a name at its first free place, its forms tried from the
                // `from`th on; answers the form that stands, or none. A box's name
                // would rather be long than at its first side; a dot's or a
                // mark's rather beside it than long.
                var set = function (name, from) {
                  var of = name.getAttribute("data-of");
                  var at = (name.getAttribute("data-box") || "").split(" ").map(parseFloat);
                  var box = { left: (at[0] / 100) * area.width, top: (at[1] / 100) * area.height, right: (at[2] / 100) * area.width, bottom: (at[3] / 100) * area.height };
                  if (of === "last" && dots[0]) box = dots[0];
                  var forms = Array.prototype.slice.call(name.children, from);
                  var sides = (name.getAttribute("data-sides") || "").split(" ");
                  var show = function (form) {
                    for (var k = 0; k < name.children.length; k++) name.children[k].hidden = name.children[k] !== form;
                    return own(name);
                  };
                  var tries = [];
                  if (name.getAttribute("data-kind") === "box") {
                    forms.forEach(function (form) { sides.forEach(function (side) { tries.push([form, side]); }); });
                  } else {
                    sides.forEach(function (side) { forms.forEach(function (form) { tries.push([form, side]); }); });
                  }
                  for (var t = 0; t < tries.length; t++) {
                    var size = show(tries[t][0]);
                    var spot = self.at(tries[t][1], box, size.width, size.height, area);
                    // Past a hairline that would cross it, one way or the other.
                    var ys = [spot.y];
                    hairlines.forEach(function (y) {
                      if (y > spot.y - 1 && y < spot.y + size.height + 1) ys.push(y + 1.5, y - size.height - 1.5);
                    });
                    for (var m = 0; m < ys.length && size.width > 0; m++) {
                      var r = { left: spot.x, right: spot.x + size.width, top: ys[m], bottom: ys[m] + size.height };
                      if (!free(r, of)) continue;
                      name.style.left = r.left + "px";
                      name.style.top = r.top + "px";
                      name.setAttribute("data-fits", "");
                      placed.push(r);
                      return from + forms.indexOf(tries[t][0]);
                    }
                  }
                  name.removeAttribute("data-fits");
                  return null;
                };
                // Sets every name; answers whether each box's has more than its
                // shortest form, where it has more than one.
                var setAll = function (boxesFrom) {
                  var whole = true;
                  placed = [];
                  Array.prototype.forEach.call(names, function (name) {
                    var ofBox = name.getAttribute("data-kind") === "box";
                    var last = name.children.length - 1;
                    var form = set(name, ofBox && boxesFrom === "shortest" ? last : 0);
                    if (ofBox && last > 0 && (form === null || form === last)) whole = false;
                  });
                  return whole;
                };
                if (!setAll("longest")) setAll("shortest");
                // Each node once: watching it again would answer at once, for ever.
                var observer = this.resizeObserver;
                if (observer) {
                  [this.el].concat(Array.prototype.slice.call(names)).forEach(function (node) {
                    if (node.plotNameWatched) return;
                    node.plotNameWatched = true;
                    observer.observe(node);
                  });
                }
              }
            };

            // Hover/touch crosshair for the portfolio performance chart
            // (#336/#411). Deliberately minimal — a vertical line plus a
            // date/%/€ tooltip, no zoom and no pushEvents — so it never fires
            // an event the portfolio LiveView does not handle. The data table
            // in the figure is the accessible fallback; everything here is a
            // defensively-guarded enhancement.

            // Instant custom hover tooltip for the allocation sunburst. The
            // native SVG <title> has a browser-imposed delay; this hook reads
            // each slice's data-label/data-value/data-percent attributes and
            // shows a div immediately on hover. The <title> stays in the
            // markup as a no-JS fallback. Position is fixed to the pointer so
            // it works regardless of the chart's layout context.
            Hooks.SunburstTooltip = {
              mounted: function () {
                this.tooltip = document.createElement("div");
                this.tooltip.className = "sunburst-tooltip";
                this.tooltip.hidden = true;
                this.tooltip.setAttribute("role", "status");
                // In a dialog its own, which the page's would lie under.
                (this.el.closest("dialog") || document.body).appendChild(this.tooltip);

                // #1366 (Sprint 24 P1's build on #1388): pointer events, so
                // a touch is told from a mouse. A tap's compatibility mouse
                // events showed the tooltip, and no mouseout ever came to
                // hide it, also after the selection cleared; on touch the
                // centre is the tooltip (issue 793), so a touch shows none.
                var self = this;
                this.onOver = function (event) { if (!self.touch(event)) self.handleOver(event); };
                this.onMove = function (event) { if (!self.touch(event)) self.handleMove(event); };
                this.onOut = function (event) { if (!self.touch(event)) self.handleOut(event); };

                this.el.addEventListener("pointerover", this.onOver);
                this.el.addEventListener("pointermove", this.onMove);
                this.el.addEventListener("pointerout", this.onOut);
              },
              // A touch pointer hides the tooltip and is handled no further.
              touch: function (event) {
                if (event.pointerType !== "touch") return false;
                if (this.tooltip) this.tooltip.hidden = true;
                return true;
              },
              updated: function () {
                this.hide();
              },
              destroyed: function () {
                this.el.removeEventListener("pointerover", this.onOver);
                this.el.removeEventListener("pointermove", this.onMove);
                this.el.removeEventListener("pointerout", this.onOut);
                if (this.tooltip && this.tooltip.parentNode) {
                  this.tooltip.parentNode.removeChild(this.tooltip);
                }
              },
              segmentFrom: function (target) {
                if (!target || !target.closest) return null;
                return target.closest(".sunburst-seg");
              },
              handleOver: function (event) {
                var seg = this.segmentFrom(event.target);
                if (!seg) return;
                this.render(seg);
                this.position(event.clientX, event.clientY);
              },
              handleMove: function (event) {
                var seg = this.segmentFrom(event.target);
                if (!seg) {
                  this.hide();
                  return;
                }
                if (this.tooltip.hidden) this.render(seg);
                this.position(event.clientX, event.clientY);
              },
              handleOut: function (event) {
                // Hide only when the pointer leaves the slice entirely, not
                // when moving between child nodes of the same <path>.
                var to = event.relatedTarget;
                if (to && this.segmentFrom(to)) return;
                this.hide();
              },
              centre: function () {
                var figure = this.el.closest(".sunburst-figure");
                return figure ? figure.querySelector("[data-role='sunburst-centre']") : null;
              },
              // Issue 793: the hovered slice reads in the centre too — the
              // touch device's tooltip — and the server's text comes back
              // from the centre's own data attributes on leave.
              paintCentre: function (label, value, percent, target) {
                var centre = this.centre();
                if (!centre) return;
                var currency = centre.getAttribute("data-currency") || "";
                var word = centre.getAttribute("data-target-word") || "target";
                var sub = percent + (target ? " · " + word + " " + target : "");
                this.writeCentre(centre, label, value + (currency ? " " + currency : ""), sub);
              },
              restoreCentre: function () {
                var centre = this.centre();
                if (!centre) return;
                this.writeCentre(
                  centre,
                  centre.getAttribute("data-label") || "",
                  centre.getAttribute("data-value") || "",
                  centre.getAttribute("data-sub") || ""
                );
              },
              writeCentre: function (centre, label, value, sub) {
                var l = centre.querySelector(".sunburst-centre__label");
                var v = centre.querySelector(".sunburst-centre__value");
                var s = centre.querySelector(".sunburst-centre__sub");
                if (l) l.textContent = label;
                if (v) window.Portfolixir.writeMaskedText(v, value);
                if (s) s.textContent = sub;
              },
              render: function (seg) {
                var label = seg.getAttribute("data-label") || "";
                var value = seg.getAttribute("data-value") || "";
                var percent = seg.getAttribute("data-percent") || "";
                var target = seg.getAttribute("data-target") || "";
                this.paintCentre(label, seg.getAttribute("data-short") || value, percent, target);
                this.tooltip.textContent = "";

                var name = document.createElement("div");
                name.className = "sunburst-tooltip__name";
                name.textContent = label;
                this.tooltip.appendChild(name);

                var meta = document.createElement("div");
                meta.className = "sunburst-tooltip__meta";
                window.Portfolixir.writeMaskedText(meta, percent + (value ? " · " + value : ""));
                this.tooltip.appendChild(meta);

                this.tooltip.hidden = false;
              },
              position: function (clientX, clientY) {
                var pad = 12;
                var tipWidth = this.tooltip.offsetWidth || 120;
                var tipHeight = this.tooltip.offsetHeight || 32;
                var x = clientX + pad;
                var y = clientY + pad;
                if (x + tipWidth + pad > window.innerWidth) {
                  x = clientX - tipWidth - pad;
                }
                if (x < pad) x = pad;
                if (y + tipHeight + pad > window.innerHeight) {
                  y = clientY - tipHeight - pad;
                }
                if (y < pad) y = pad;
                this.tooltip.style.left = x + "px";
                this.tooltip.style.top = y + "px";
              },
              hide: function () {
                if (this.tooltip) this.tooltip.hidden = true;
                this.restoreCentre();
              }
            };

            // Native dialog modals (UX-DR9, issue 646): showModal() supplies
            // the focus trap, background inertness and Esc handling the old
            // div-based modals only asserted. The cancel event (Esc) is
            // prevented so LiveView owns the close — the server removes the
            // dialog from the DOM.
            Hooks.ModalDialog = {
              mounted: function () {
                // The trigger that had focus when the dialog opened; restored
                // on close because the server removes the dialog from the DOM,
                // which forfeits the native focus-restore (UX-DR9). A dialog
                // opened from a row menu finds the menu gone and the focus on
                // <body> (U1, #912): that is no opener, so the fallback below
                // takes the focus, never <body> (WCAG 2.4.3).
                var active = document.activeElement;
                this.opener = active && active !== document.body ? active : null;
                // Where the dialog's own write takes its trigger off the page
                // (the release of the last manual quote, closing act γ D2),
                // `data-focus-fallback` names where the focus goes instead.
                this.focusFallback = this.el.getAttribute("data-focus-fallback");
                // A dialog that is a sheet only on the phone (#803, the
                // booking drawer): `data-sheet-below="720"` opens it modally
                // up to that width and non-modally — in flow, beside the
                // content — above it. Esc closes both; the non-modal branch
                // handles the key itself, because only showModal() fires
                // `cancel`.
                this.sheetBelow = parseInt(this.el.getAttribute("data-sheet-below") || "0", 10);
                // The template never renders `open`, so a patch would remove
                // it. Opening the dialog again brings it back and puts the
                // focus on its first control: of a word typed into a form
                // that answers each key, one letter arrived. LiveView is
                // told to leave the attribute alone.
                this.js().ignoreAttributes(this.el, "open");
                this.showModal();
                var self = this;
                this.onCancel = function (e) {
                  e.preventDefault();
                  self.close();
                };
                this.onKeydown = function (e) {
                  if (e.key === "Escape" && !self.modal()) {
                    e.preventDefault();
                    self.close();
                  }
                };
                // A browser may force-close a modal without a cancelable
                // cancel (Chromium CloseWatcher). Tell the server, so client
                // and assigns cannot desync.
                this.onClose = function () {
                  if (self.el.isConnected && !self.el.open) {
                    self.close();
                  }
                };
                this.el.addEventListener("cancel", this.onCancel);
                this.el.addEventListener("close", this.onClose);
                this.el.addEventListener("keydown", this.onKeydown);
                // A note the server puts at the head of a scrolled body (a
                // merge's changed plan or refusal) is brought into view.
                this.handleEvent("modal:scroll-top", function (payload) {
                  if (payload && payload.id === self.el.id) {
                    var body = self.el.querySelector(".modal-body");
                    if (body) body.scrollTop = 0;
                  }
                });
              },
              // A dialog that is closed after a patch all the same would be
              // hidden mid-interaction: it opens again.
              updated: function () {
                this.showModal();
              },
              destroyed: function () {
                this.el.removeEventListener("cancel", this.onCancel);
                this.el.removeEventListener("close", this.onClose);
                this.el.removeEventListener("keydown", this.onKeydown);
                if (this.el.open && typeof this.el.close === "function") {
                  this.el.close();
                }
                this.returnFocus();
              },
              // Where the focus goes once the server has removed the dialog
              // (UX-DR9, WCAG 2.4.3) — only when it went with the dialog: a
              // dialog that opened from this one keeps it. A result the
              // close shows (`data-focus-result`, the page's result slot)
              // comes into view first; the target then takes the focus
              // without scrolling, and is brought into view only when it is
              // out of it — so closing never jumps the page to its top
              // (U1, #912, the closing act R3).
              returnFocus: function () {
                var active = document.activeElement;
                if (active && active !== document.body && active.isConnected) return;
                var target = this.returnTarget();
                if (!target || typeof target.focus !== "function") return;
                var shown = this.el.getAttribute("data-focus-result");
                var result = shown && document.querySelector(shown);
                if (result) result.scrollIntoView({ block: "nearest" });
                target.focus({ preventScroll: true });
                this.bringIntoView(target);
              },
              // In view means below the sticky top bar and above the compact
              // window's tab bar, which the target's scroll margins state.
              bringIntoView: function (target) {
                var box = target.getBoundingClientRect();
                var style = getComputedStyle(target);
                var top = parseFloat(style.scrollMarginTop) || 0;
                var bottom = parseFloat(style.scrollMarginBottom) || 0;
                if (box.top < top || box.bottom > window.innerHeight - bottom) {
                  target.scrollIntoView({ block: "nearest" });
                }
              },
              // The opener while it is on the page; else the first of
              // `data-focus-return` — a history row's two kebabs, the
              // table's and the phone row's — that is on the page and
              // visible; else `data-focus-fallback`, for a target the
              // dialog's own write took off the page (the row it deleted,
              // the last manual quote it released).
              returnTarget: function () {
                if (this.opener && this.opener.isConnected) return this.opener;
                var list = this.el.getAttribute("data-focus-return");
                var candidates = list ? document.querySelectorAll(list) : [];
                for (var i = 0; i < candidates.length; i++) {
                  if (candidates[i].getClientRects().length > 0) return candidates[i];
                }
                return this.focusFallback ? document.querySelector(this.focusFallback) : null;
              },
              modal: function () {
                return !this.sheetBelow ||
                  window.matchMedia("(max-width: " + this.sheetBelow + "px)").matches;
              },
              showModal: function () {
                if (this.el.open) return;
                if (this.modal()) {
                  if (typeof this.el.showModal === "function") this.el.showModal();
                } else if (typeof this.el.show === "function") {
                  this.el.show();
                }
              },
              close: function () {
                var event = this.el.getAttribute("data-close-event");
                if (event) {
                  this.pushEventTo(this.el, event, {});
                }
              }
            };

            // The dialog „Widget hinzufügen“ (Sprint 46, lane V;
            // `PortfolixirWeb.Dashboard.AddDialog`; board
            // ux-design-2027-01-01-sprint46/02): the preview as wide as the
            // widget will be on the dashboard under it, the list walked by
            // the arrow keys, and the focus where a narrow window's step went.
            Hooks.WidgetAdd = {
              // The list and the look stand side by side (`app.css`, lane V).
              beside: function () { return window.matchMedia("(width >= 900px)").matches; },
              mounted: function () {
                var self = this;
                var el = this.el;
                this.step = el.dataset.step;
                this.noted = this.note();
                this.onKeydown = function (event) { self.walk(event); };
                // What a press in the preview may not do is leave the page: the
                // edit under the dialog is not stored yet. A link opens a tab of
                // its own, which LiveView then leaves to the browser; a form
                // that would load a page is not sent.
                this.onClick = function (event) {
                  var link = event.target.closest && event.target.closest(".widget-add__stage a[href]");
                  if (!link || (link.getAttribute("href") || "").charAt(0) === "#") return;
                  link.target = "_blank";
                  link.rel = "noopener";
                };
                this.onSubmit = function (event) {
                  var form = event.target;
                  if (form.closest(".widget-add__stage") && !form.hasAttribute("phx-submit")) event.preventDefault();
                };
                el.addEventListener("keydown", this.onKeydown);
                el.addEventListener("click", this.onClick, true);
                el.addEventListener("submit", this.onSubmit, true);
                // The page under the dialog stays where it is. The room of its
                // scroll bar is kept, so the dashboard keeps the width the
                // preview is measured by.
                var page = document.documentElement;
                if (window.innerWidth > page.clientWidth) page.style.scrollbarGutter = "stable";
                page.style.overflow = "hidden";
                this.sizes = new ResizeObserver(function () { self.fit(); });
                this.watch();
                this.fit();
                // Beside an empty place the first kind is shown at once.
                if (!el.dataset.kind && this.beside()) {
                  var first = el.querySelector("[role='radio']");
                  if (first) this.pushEvent("add_look", { kind: first.dataset.kind });
                }
              },
              beforeUpdate: function () {
                this.held = this.el.contains(document.activeElement);
              },
              updated: function () {
                this.watch();
                this.fit();
                var from = this.step;
                this.step = this.el.dataset.step;
                if (this.step !== from) { this.follow(from); return; }
                // „Undo“ goes with what it took back.
                var add = this.el.querySelector("[data-role='add-widget']");
                if (this.held && add && !this.el.contains(document.activeElement)) add.focus({ preventScroll: true });
              },
              // What the last step's widget says of it, under its tile.
              note: function () {
                var note = document.querySelector(".widget__note.is-shown");
                return note && note.textContent;
              },
              destroyed: function () {
                clearTimeout(this.pending);
                this.sizes.disconnect();
                // The widget added is seen, with its note over the bar.
                if (this.note() && this.note() !== this.noted) {
                  document.querySelector(".widget__note.is-shown").scrollIntoView({ block: "nearest", inline: "nearest" });
                }
                document.documentElement.style.overflow = "";
                document.documentElement.style.scrollbarGutter = "";
                this.el.removeEventListener("keydown", this.onKeydown);
                this.el.removeEventListener("click", this.onClick, true);
                this.el.removeEventListener("submit", this.onSubmit, true);
              },
              row: function (kind) {
                return kind && document.getElementById("widget-add-kind-" + kind);
              },
              // The control pressed is gone with its step, so the focus goes on.
              // Beside each other the choice and the look are one step; the
              // question where the widget goes stands in the look's place.
              follow: function (from) {
                var to;
                if (this.step === "where") {
                  to = this.el.querySelector("#widget-add-look-title");
                } else if (from === "where" && this.step === "look") {
                  if (document.activeElement.closest(".widget-add__choice")) return;
                  to = this.el.querySelector("[data-role='add-widget']");
                } else if (!this.beside()) {
                  to = this.step === "look"
                    ? this.el.querySelector("#widget-add-look-title")
                    : this.row(this.el.dataset.kind);
                }
                if (to) { to.focus({ preventScroll: true }); to.scrollIntoView({ block: "nearest" }); }
              },
              // A group of radio buttons: the arrow keys go to the next one and
              // look at it, where the look stands beside the list, once the key
              // rests; each look starts reads. Enter and the space bar press it.
              walk: function (event) {
                var at = event.target.closest && event.target.closest("[role='radio']");
                if (!at || event.ctrlKey || event.metaKey || event.altKey) return;
                var rows = Array.prototype.slice.call(at.parentNode.querySelectorAll("[role='radio']"));
                var i = rows.indexOf(at);
                var last = rows.length - 1;
                var to = { ArrowDown: i === last ? 0 : i + 1, ArrowRight: i === last ? 0 : i + 1,
                  ArrowUp: i === 0 ? last : i - 1, ArrowLeft: i === 0 ? last : i - 1,
                  Home: 0, End: last }[event.key];
                if (to === undefined) return;
                event.preventDefault();
                rows[to].focus();
                clearTimeout(this.pending);
                if (!this.beside()) return;
                var self = this;
                this.pending = setTimeout(function () {
                  self.pushEvent("add_look", { kind: rows[to].dataset.kind });
                }, 250);
              },
              // The stage of this look, the page's dashboard and the preview in
              // it: each can change its size on its own.
              watch: function () {
                var self = this;
                var stage = this.el.querySelector(".widget-add__stage");
                if (stage === this.stage) return;
                this.stage = stage;
                this.sizes.disconnect();
                if (!stage) return;
                this.js().ignoreAttributes(stage, "style");
                this.js().ignoreAttributes(this.el, "data-columns");
                this.like = document.querySelector(this.el.dataset.like);
                [stage, stage.firstElementChild, this.like].forEach(function (node) {
                  if (node) self.sizes.observe(node);
                });
              },
              // The preview is laid out at the width of the page's dashboard, so
              // the widget takes the width and the form it will have there; what
              // is wider than the stage is drawn smaller, never cut.
              fit: function () {
                var stage = this.stage;
                var tile = stage && stage.querySelector("[data-widget-kind]");
                if (!tile) return;
                var wide = this.like && getComputedStyle(this.like);
                var width = wide
                  ? this.like.clientWidth - parseFloat(wide.paddingLeft) - parseFloat(wide.paddingRight)
                  : stage.clientWidth;
                stage.style.setProperty("--preview-width", width + "px");
                var grid = getComputedStyle(tile.parentNode).gridTemplateColumns.split(" ").length;
                this.el.dataset.columns = grid === 12 ? "grid" : "one";
                var inset = getComputedStyle(stage);
                var room = stage.clientWidth - parseFloat(inset.paddingLeft) - parseFloat(inset.paddingRight);
                var scale = Math.min(1, room / tile.offsetWidth);
                stage.style.setProperty("--preview-scale", scale === 1 ? "none" : "scale(" + scale + ")");
                stage.style.setProperty("--preview-height", Math.ceil(stage.firstElementChild.offsetHeight * scale) + "px");
              }
            };

            // A form that opens in the page, away from the button that opened
            // it (#1729, the crash windows' forms): it takes the focus into
            // its first field and comes into view, and gives the focus back
            // as a dialog does once the server has removed it. A row's
            // button is named (`data-focus-return`), not remembered: the
            // rows are patched meanwhile, and the same button stands in the
            // table and in the phone row.
            Hooks.InlineForm = {
              returnFocus: Hooks.ModalDialog.returnFocus,
              returnTarget: Hooks.ModalDialog.returnTarget,
              bringIntoView: Hooks.ModalDialog.bringIntoView,
              mounted: function () {
                this.focusFallback = this.el.getAttribute("data-focus-fallback");
                this.takeFocus();
              },
              // Another row's button pressed while the form stands: the same
              // element, for another record.
              updated: function () {
                if (this.el.getAttribute("data-focus-return") !== this.openedBy) this.takeFocus();
              },
              destroyed: function () {
                this.returnFocus();
              },
              takeFocus: function () {
                var active = document.activeElement;
                this.openedBy = this.el.getAttribute("data-focus-return");
                this.opener = this.openedBy || active === document.body ? null : active;
                var field = this.el.querySelector("input:not([type='hidden']), select, textarea");
                if (field) field.focus({ preventScroll: true });
                this.bringIntoView(this.el);
              }
            };

            // ⓘ panels (issue 1336, board ux-design-2026-11-01-sprint22/01-i1
            // ⑦): every `details.metric-tooltip` is placed by one capture
            // listener on the document, not one hook per ⓘ, so the ~30 call
            // sites need no id. A panel opens upward (the stylesheet's
            // default) unless its top would be above its box (below), then
            // below (`data-place="below"`); a section's ⓘ on its basis line
            // the other way round (below, then upward); `--tip-shift` moves it so both
            // edges stay 1 rem inside the box's width: the panels of the
            // cash flow started above the page top and ran to x = 586 on
            // a 390 px phone. `toggle` does not bubble, so the listener
            // captures it. A LiveView patch removes every attribute the
            // server did not render, so a page that patches while a panel
            // is open (an async figure landing) stripped the placement: the
            // observer puts the measured one back.
            //
            // The box a panel must stay inside (the stacked PR's closing
            // act): the viewport, narrowed to every ancestor that clips
            // it — the merge dialog's scrolling `.modal-body` hid ~116 px
            // of the external flows' panel at 1280 px — and, outside a
            // dialog, to below the sticky top bar: the main content area
            // starts there and scrolls under it, so a heading's ⓘ near the
            // top opened over the 52-px bar (Snapshots at 1280, Risk at
            // 390). A dialog sits above the bar, so the bar is no limit in
            // one.
            var infoTipBox = function (tip) {
              var root = document.documentElement;
              var box = { top: 0, left: 0, right: root.clientWidth, bottom: root.clientHeight };
              for (var el = tip.parentElement; el && el !== document.body && el !== root; el = el.parentElement) {
                var style = window.getComputedStyle(el);
                if (style.overflowX !== "visible" || style.overflowY !== "visible") {
                  var clip = el.getBoundingClientRect();
                  box.top = Math.max(box.top, clip.top);
                  box.left = Math.max(box.left, clip.left);
                  box.right = Math.min(box.right, clip.right);
                  box.bottom = Math.min(box.bottom, clip.bottom);
                }
              }
              var bar = tip.closest("dialog") ? null : document.querySelector(".topbar");
              if (bar) box.top = Math.max(box.top, bar.getBoundingClientRect().bottom);
              // The compact window's tab bar (Sprint 31 D7) covers the foot
              // of the content, and the short-wide window's rail its left
              // edge: a panel stays clear of whichever shows.
              var tabs = tip.closest("dialog") ? null : document.getElementById("app-tabbar");
              var tabsBox = tabs && tabs.getClientRects().length ? tabs.getBoundingClientRect() : null;
              if (tabsBox && tabsBox.width >= root.clientWidth - 1) {
                box.bottom = Math.min(box.bottom, tabsBox.top);
              } else if (tabsBox && tabsBox.width > 0) {
                box.left = Math.max(box.left, tabsBox.right);
              }
              return box;
            };
            var infoTipPlaces = new WeakMap();
            window.Portfolixir.placeInfoTip = function (tip) {
              var panel = tip.querySelector("p[role='tooltip']") || tip.querySelector("p");
              tip.removeAttribute("data-place");
              tip.style.removeProperty("--tip-shift");
              infoTipPlaces.delete(tip);
              if (!panel || !tip.open) return;
              var edge = 16;
              var box = infoTipBox(tip);
              var rect;
              // A section's ⓘ on its basis line (PR 2's closing act, board
              // ux-design-2026-11-12-sprint29/06 ⑬) opens under the line,
              // so it never covers the sentence it belongs to; above it
              // only where the box has no room below and room above.
              if (tip.matches(".metric-tooltip--section") && tip.closest(".summary-basis, .detail-tab-hint")) {
                tip.setAttribute("data-place", "below");
                rect = panel.getBoundingClientRect();
                if (rect.bottom > box.bottom) {
                  tip.removeAttribute("data-place");
                  rect = panel.getBoundingClientRect();
                  if (rect.top < box.top) {
                    tip.setAttribute("data-place", "below");
                    rect = panel.getBoundingClientRect();
                  }
                }
              } else {
                rect = panel.getBoundingClientRect();
                if (rect.top < box.top) {
                  tip.setAttribute("data-place", "below");
                  rect = panel.getBoundingClientRect();
                }
              }
              var shift = 0;
              if (rect.right > box.right - edge) shift = box.right - edge - rect.right;
              if (rect.left + shift < box.left + edge) shift = box.left + edge - rect.left;
              if (shift) tip.style.setProperty("--tip-shift", Math.round(shift) + "px");
              infoTipPlaces.set(tip, {
                place: tip.getAttribute("data-place"),
                shift: tip.style.getPropertyValue("--tip-shift")
              });
            };
            // Sprint 23 C1 (the owner's report of 2026-11-02): the ⓘ panels
            // behave as one popover. Each was a `<details>` that only its
            // own summary closed, so two stayed open side by side and a
            // click elsewhere left a panel over the figures. Opening one
            // closes every other, synchronously on its summary's click,
            // which mouse, Enter and Space all dispatch before the native
            // toggle. Not on `toggle`: that event runs as its own task, so
            // an earlier ⓘ's late toggle closed a newer one opened in
            // between (and the newer one's toggle was then dropped). A
            // pointer going down anywhere but inside an open ⓘ closes it.
            // `pointerdown`, not `click`: iOS fires no click on a tap on
            // plain text. Neither cancels the event nor moves the focus, so
            // the click lands where it was aimed.
            var closeInfoTipsBut = function (keep) {
              document.querySelectorAll("details.metric-tooltip[open]").forEach(function (tip) {
                if (tip !== keep && !tip.contains(keep)) tip.removeAttribute("open");
              });
            };
            document.addEventListener("toggle", function (event) {
              var tip = event.target;
              if (tip && tip.matches && tip.matches("details.metric-tooltip")) {
                window.Portfolixir.placeInfoTip(tip);
              }
            }, true);
            document.addEventListener("click", function (event) {
              var summary = event.target && event.target.closest ? event.target.closest("summary") : null;
              var tip = summary && summary.parentElement;
              if (!tip || !tip.matches("details.metric-tooltip") || tip.open) return;
              if (tip.querySelector("summary") !== summary) return;
              closeInfoTipsBut(tip);
            }, true);
            document.addEventListener("pointerdown", function (event) {
              var target = event.target;
              var inside = target && target.closest ? target.closest("details.metric-tooltip") : null;
              closeInfoTipsBut(inside);
            }, true);
            // Issue 1342 (board 01 ⑧): Escape closes the open ⓘ the focus
            // is in and returns the focus to its summary. The key is
            // consumed, so an ⓘ inside a drawer or a dialog closes alone.
            document.addEventListener("keydown", function (event) {
              if (event.key !== "Escape" || !event.target || !event.target.closest) return;
              var tip = event.target.closest("details.metric-tooltip[open]");
              if (!tip) return;
              event.preventDefault();
              event.stopPropagation();
              tip.removeAttribute("open");
              var summary = tip.querySelector("summary");
              if (summary && typeof summary.focus === "function") summary.focus();
            }, true);
            new MutationObserver(function (records) {
              records.forEach(function (record) {
                var tip = record.target;
                var placed = infoTipPlaces.get(tip);
                if (!placed || !tip.open) return;
                if (placed.place && tip.getAttribute("data-place") !== placed.place) {
                  tip.setAttribute("data-place", placed.place);
                }
                if (placed.shift && tip.style.getPropertyValue("--tip-shift") !== placed.shift) {
                  tip.style.setProperty("--tip-shift", placed.shift);
                }
              });
            }).observe(document.documentElement, {
              subtree: true,
              attributes: true,
              attributeFilter: ["data-place", "style"]
            });

            // #801: a <details> popover on its trigger. Esc closes it and
            // returns focus to the summary; the server closes it with
            // "close-popover" (naming the details id) once a choice applied.
            Hooks.PopoverDisclosure = {
              mounted: function () {
                var self = this;
                this.open = this.el.open;
                // The native summary toggle is the user's choice; a server
                // patch of the popover's body (a refused range reporting
                // its violation) must not close it. LiveView removes every
                // attribute the server did not render — `open` included —
                // so the hook remembers the toggle and restores it after
                // each patch.
                this.onToggle = function () {
                  self.open = self.el.open;
                };
                this.onKeydown = function (e) {
                  if (e.key === "Escape" && self.el.open) {
                    e.preventDefault();
                    self.closeAndFocus();
                  }
                };
                this.el.addEventListener("toggle", this.onToggle);
                this.el.addEventListener("keydown", this.onKeydown);
                this.handleEvent("close-popover", function (payload) {
                  if (payload && payload.id === self.el.id && self.el.open) {
                    self.closeAndFocus();
                  }
                });
              },
              // The browser dispatches `toggle` later, in a task of its
              // own, so a patch that lands between a click and that event
              // (a load landing as the operator opens the popover) found
              // the hook still holding "closed": it reads the state again
              // just before each patch, as DisclosureState does.
              beforeUpdate: function () {
                this.open = this.el.open;
              },
              updated: function () {
                if (this.open && !this.el.open) this.el.setAttribute("open", "");
              },
              destroyed: function () {
                this.el.removeEventListener("toggle", this.onToggle);
                this.el.removeEventListener("keydown", this.onKeydown);
              },
              closeAndFocus: function () {
                this.open = false;
                this.el.removeAttribute("open");
                var summary = this.el.querySelector("summary");
                if (summary && typeof summary.focus === "function") summary.focus();
              }
            };

            // Issue 1330: the sidebar's rail checkbox. The server renders it
            // without `checked`, and a patch syncs the property to that
            // render, so a collapsed rail re-opened on any click that
            // updated the page. The checkbox is phx-update="ignore", and
            // this hook owns the collapsed state: it remembers each change
            // and re-applies it after every patch.
            //
            // Sprint 24 P2 (#1357): the rail also survives a full page load
            // and a live redirect. Above the phone breakpoint a change asks
            // the server to remember it (GET /preferences/rail, a signed
            // cookie, PortfolixirWeb.RailScope), which renders the next page
            // as <html data-rail="collapsed">; the CSS shows the rail
            // collapsed while that attribute and the checkbox disagree. Once
            // mounted on a wide screen the hook folds the attribute into the
            // checkbox, so `checked` means collapsed again. A live redirect
            // renders a fresh, unchecked checkbox under the same <html>, so
            // the rail's state is kept here, for the document's lifetime,
            // and handed to it. Below the breakpoint the checkbox opens the
            // off-canvas sidebar instead: that is never remembered, and the
            // remembered rail stays on <html> for a wider screen.
            //
            // Closing act, P2: the breakpoint can be crossed on a mounted
            // page (a phone turned upright, a window dragged narrow). Going
            // narrow, a checked box would read as an open drawer, so the
            // hook unchecks it and keeps the collapsed rail in data-rail;
            // going wide, it settles the rail back into the checkbox.
            var railCollapsed = null;
            var railQuery = window.matchMedia("(max-width: 900px)");
            var railWide = function () {
              return !railQuery.matches;
            };
            var railRemembered = function () {
              return document.documentElement.getAttribute("data-rail") === "collapsed";
            };
            var settleRail = function (el) {
              if (railWide()) {
                document.documentElement.removeAttribute("data-rail");
                el.checked = railCollapsed;
              } else if (railCollapsed) {
                document.documentElement.setAttribute("data-rail", "collapsed");
              } else {
                document.documentElement.removeAttribute("data-rail");
              }
            };
            var rememberRail = function (collapsed) {
              var url = "/preferences/rail?rail=" + (collapsed ? "collapsed" : "expanded");
              window.fetch(url, { credentials: "same-origin", cache: "no-store", keepalive: true })
                .catch(function () {});
            };
            Hooks.SidebarRail = {
              mounted: function () {
                var self = this;
                if (railCollapsed === null) {
                  railCollapsed = railWide() ? railRemembered() !== this.el.checked : railRemembered();
                }
                settleRail(this.el);
                this.checked = this.el.checked;
                this.onChange = function () {
                  self.checked = self.el.checked;
                  if (railWide()) {
                    railCollapsed = railRemembered() !== self.el.checked;
                    settleRail(self.el);
                    self.checked = self.el.checked;
                    rememberRail(railCollapsed);
                  }
                };
                this.el.addEventListener("change", this.onChange);
                this.onBreakpoint = function () {
                  if (!railWide()) self.el.checked = false;
                  settleRail(self.el);
                  self.checked = self.el.checked;
                };
                railQuery.addEventListener("change", this.onBreakpoint);
              },
              updated: function () {
                this.el.checked = this.checked;
              },
              destroyed: function () {
                this.el.removeEventListener("change", this.onChange);
                railQuery.removeEventListener("change", this.onBreakpoint);
              }
            };

            // #869 (review round DC-C1): a <details> inside a live form —
            // the booking drawer's costs. LiveView removes every attribute
            // the server did not render, `open` included, so the first
            // keystroke into a field inside it folded it shut around that
            // field, whether the operator opened it or the server did (a
            // refused fee opens it). The hook remembers the toggle and
            // restores it after each patch; no Esc handling, which belongs
            // to the drawer the disclosure sits in. The browser dispatches
            // `toggle` later, in a task of its own, so a patch that lands
            // between a click and that event (Holdings' benchmark picker,
            // opened while the page's loads ran; #1416's closing act) found
            // the hook still holding "closed": it reads the state again just
            // before each patch.
            Hooks.DisclosureState = {
              mounted: function () {
                var self = this;
                this.open = this.el.open;
                this.onToggle = function () {
                  self.open = self.el.open;
                };
                this.el.addEventListener("toggle", this.onToggle);
              },
              beforeUpdate: function () {
                this.open = this.el.open;
              },
              updated: function () {
                if (this.open && !this.el.open) this.el.setAttribute("open", "");
              },
              destroyed: function () {
                this.el.removeEventListener("toggle", this.onToggle);
              }
            };

            // „Rendite je Monat“ (Sprint 46 W7, board
            // ux-design-2027-01-01-sprint46/01 ⑦): the month that is pressed
            // or has the focus is read under the table, in the words its cell
            // carries. The table is one stop of the Tab key; the arrows, Home
            // and End lead from month to month. Until one is chosen the server
            // names the month, and a patch writes that one again, so the hook
            // puts the chosen one back.
            Hooks.MonthPick = {
              mounted: function () {
                var self = this;
                this.chosen = null;
                this.onFocus = function (e) {
                  var cell = self.cell(e.target);
                  if (cell) self.choose(cell);
                };
                this.onClick = function (e) {
                  var cell = self.cell(e.target);
                  if (cell) cell.focus({ preventScroll: true });
                };
                this.onKey = function (e) { self.key(e); };
                this.el.addEventListener("focusin", this.onFocus);
                this.el.addEventListener("click", this.onClick);
                this.el.addEventListener("keydown", this.onKey);
              },
              updated: function () {
                var self = this;
                this.cells(this.el).some(function (cell) {
                  if (self.chosen !== self.named(cell)) return false;
                  self.choose(cell);
                  return true;
                });
              },
              destroyed: function () {
                this.el.removeEventListener("focusin", this.onFocus);
                this.el.removeEventListener("click", this.onClick);
                this.el.removeEventListener("keydown", this.onKey);
              },
              cell: function (target) {
                return target.closest ? target.closest("td[data-name]") : null;
              },
              cells: function (within) {
                return Array.prototype.slice.call(within.querySelectorAll("td[data-name]"));
              },
              named: function (cell) { return cell.getAttribute("data-name"); },
              choose: function (cell) {
                var self = this;
                this.chosen = this.named(cell);
                this.cells(this.el).forEach(function (other) {
                  other.setAttribute("aria-selected", other === cell ? "true" : "false");
                  other.tabIndex = other === cell ? 0 : -1;
                });
                ["name", "figure"].forEach(function (part) {
                  window.Portfolixir.writeMaskedText(
                    self.el.querySelector("[data-role='months-reading'] [data-read='" + part + "']"),
                    cell.getAttribute(part === "name" ? "data-name" : "data-read")
                  );
                });
              },
              key: function (e) {
                var cell = this.cell(e.target);
                if (!cell || e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
                var row = this.cells(cell.parentElement);
                var column = this.cells(this.el).filter(function (other) {
                  return other.getAttribute("data-month") === cell.getAttribute("data-month");
                });
                var next = {
                  ArrowLeft: row[row.indexOf(cell) - 1],
                  ArrowRight: row[row.indexOf(cell) + 1],
                  ArrowUp: column[column.indexOf(cell) - 1],
                  ArrowDown: column[column.indexOf(cell) + 1],
                  Home: row[0],
                  End: row[row.length - 1]
                };
                if (!(e.key in next)) return;
                e.preventDefault();
                if (next[e.key]) next[e.key].focus();
              }
            };

            // I1 (issue 1351, board ux-design-2026-11-01-sprint22/01-i1 ③):
            // a clamped data note. The stylesheet cuts the text; the hook
            // shows „mehr“ only where the cut hides text, and on its click
            // expands the note („weniger“ folds it again). It measures
            // again when a fold around the note opens (a closed <details>
            // measures nothing) and when the note's box changes size (a
            // window resize, the page's scrollbar appearing), and re-applies
            // its state after each patch, which removes the attributes the
            // server did not render.
            Hooks.NoteClamp = {
              mounted: function () {
                var self = this;
                this.expanded = false;
                this.onClick = function (event) {
                  var more = event.target.closest && event.target.closest(".data-note__more");
                  if (!more || !self.el.contains(more)) return;
                  self.expanded = !self.expanded;
                  self.apply();
                };
                this.onToggle = function (event) {
                  if (event.target && event.target.contains && event.target.contains(self.el)) self.apply();
                };
                this.el.addEventListener("click", this.onClick);
                document.addEventListener("toggle", this.onToggle, true);
                if (window.ResizeObserver) {
                  this.resizeObserver = new ResizeObserver(function () {
                    self.apply();
                  });
                  this.resizeObserver.observe(this.el);
                }
                this.apply();
              },
              updated: function () {
                this.apply();
              },
              destroyed: function () {
                this.el.removeEventListener("click", this.onClick);
                document.removeEventListener("toggle", this.onToggle, true);
                if (this.resizeObserver) this.resizeObserver.disconnect();
              },
              apply: function () {
                var text = this.el.querySelector(".data-note__text");
                var more = this.el.querySelector(".data-note__more");
                if (!text || !more) return;
                if (this.expanded) {
                  this.el.setAttribute("data-expanded", "");
                } else {
                  this.el.removeAttribute("data-expanded");
                }
                var cut = text.scrollHeight > text.clientHeight + 1;
                more.hidden = !(this.expanded || cut);
                more.setAttribute("aria-expanded", this.expanded ? "true" : "false");
                more.textContent = more.getAttribute(this.expanded ? "data-less" : "data-more");
              }
            };

            // H45 (board ux-design-2026-10-27/02-imports-mapping, Q1 B; the
            // γ7 review, R-S1): the import mapping's radio cards. A native
            // radio group checks a card on every arrow key, and a check is
            // a pick that closes the picker, so the arrows, Home and End
            // only move the focus between the cards here; Space (natively)
            // or Enter picks the focused card. Enter never reaches the
            // import form around the cards, which it would submit.
            Hooks.RemapCards = {
              mounted: function () {
                var self = this;
                this.onKey = function (e) { self.key(e); };
                this.el.addEventListener("keydown", this.onKey);
              },
              destroyed: function () {
                this.el.removeEventListener("keydown", this.onKey);
              },
              key: function (e) {
                var radios = Array.prototype.slice.call(
                  this.el.querySelectorAll('input[type="radio"]:not([disabled])')
                );
                var i = radios.indexOf(e.target);
                if (i < 0) return;
                var next = null;
                switch (e.key) {
                  case "ArrowDown":
                  case "ArrowRight":
                    next = radios[(i + 1) % radios.length];
                    break;
                  case "ArrowUp":
                  case "ArrowLeft":
                    next = radios[(i - 1 + radios.length) % radios.length];
                    break;
                  case "Home":
                    next = radios[0];
                    break;
                  case "End":
                    next = radios[radios.length - 1];
                    break;
                  case "Enter":
                    e.preventDefault();
                    if (!e.target.checked) e.target.click();
                    return;
                  default:
                    return;
                }
                e.preventDefault();
                next.focus();
              }
            };

            // ADR-0050 §12 (closing act γ D8): a link that opens a merge
            // record (`?merge=<id>#merge-records`) lands on its row, not on
            // the section under the sticky top bar: the opened entry is
            // scrolled to the top, below the bar (`scroll-margin-top`), and
            // its visible result summary takes the focus. Once per opened
            // id, so a later patch does not take the focus back.
            Hooks.MergeFocus = {
              mounted: function () { this.bring(); },
              updated: function () { this.bring(); },
              bring: function () {
                var id = this.el.getAttribute("data-focus");
                if (!id || id === this.brought) return;
                var summaries = this.el.querySelectorAll(
                  '[data-merge="' + id + '"] details.merge-manifest[open] > summary'
                );
                for (var i = 0; i < summaries.length; i++) {
                  if (summaries[i].offsetParent !== null) {
                    this.brought = id;
                    summaries[i].closest("[data-merge]").scrollIntoView({ block: "start" });
                    summaries[i].focus({ preventScroll: true });
                    return;
                  }
                }
              }
            };

            // The inline result's dismiss gives the focus back (issue 1166,
            // Sprint 21 γ8, board ux-design-2026-10-09/08-shared-copy, pick
            // N13 = A). The server removes the note and the focused × with
            // it, so the focus fell to <body> and the next Tab started at the
            // top of the page. On the ×'s click, before the server answers,
            // the focus goes to the first on the page and visible of: the
            // trigger the page names (`data-focus-return`), the control that
            // had the focus when the result arrived (the button itself, or a
            // dialog's opener once the dialog closed), or the control last
            // activated outside the slot when the focus sat on the slot
            // (#920) or on <body>; else `data-focus-fallback`, the section's
            // heading or the toolbar's first control (WCAG 2.4.3). Only the
            // dismiss moves the focus: a result arriving, or replacing
            // another, never does.
            Hooks.InlineResult = {
              mounted: function () {
                var self = this;
                this.shown = this.snapshot();
                this.trigger = null;
                this.lastAction = null;
                this.onActivate = function (event) {
                  var target = event.target;
                  if (!target || !target.closest || self.el.contains(target)) return;
                  var control = event.submitter ||
                    target.closest("button, a[href], input, select, textarea, summary, [phx-click]");
                  if (!control) return;
                  control = self.anchor(control);
                  self.lastAction = control;
                  if (self.answersShown(control)) self.trigger = control;
                };
                this.onDismiss = function (event) {
                  var target = event.target;
                  if (!target || !target.closest) return;
                  if (!target.closest("[data-role='result-dismiss']")) return;
                  var next = self.returnTarget();
                  if (next) next.focus();
                };
                document.addEventListener("click", this.onActivate, true);
                document.addEventListener("change", this.onActivate, true);
                document.addEventListener("submit", this.onActivate, true);
                this.el.addEventListener("click", this.onDismiss);
              },
              // A result that arrives, or replaces another (a second role
              // change on Accounts answering the first), names its own
              // trigger: the review of γ8, S1.
              updated: function () {
                var shown = this.snapshot();
                if (this.noteNeeded(this.shown, shown)) this.noteTrigger();
                this.shown = shown;
              },
              destroyed: function () {
                document.removeEventListener("click", this.onActivate, true);
                document.removeEventListener("change", this.onActivate, true);
                document.removeEventListener("submit", this.onActivate, true);
                this.el.removeEventListener("click", this.onDismiss);
              },
              // The result on show, as its text, or null: a busy line or an
              // empty slot is none, since only a result carries the ×.
              snapshot: function () {
                if (!this.el.querySelector("[data-role='result-dismiss']")) return null;
                return this.el.textContent.replace(/\s+/g, " ").trim();
              },
              // A control activated outside the slot while a result is on
              // show is answered by this slot (a replacement or a clear), so
              // it is the trigger at once: an answer with the same text
              // patches nothing and `updated` never runs (the γ closing act,
              // G1). Inside an open dialog the opener, activated before,
              // stays the trigger, as the dialog's controls leave with it.
              answersShown: function (control) {
                return this.shown !== null && !control.closest("dialog, [role='dialog']");
              },
              // A control inside a row menu leaves the page with its menu, so
              // the menu's opener (the kebab `data-trigger` names, the
              // PositionedMenu's markup) stands for it: the focus returns to
              // the row, not to the page's fallback (the γ closing act's
              // re-check, board 08).
              anchor: function (control) {
                var menu = control.closest("[role='menu'][data-trigger]");
                var opener = menu && document.getElementById(menu.getAttribute("data-trigger"));
                return opener || control;
              },
              // Pure: a result present now that differs from the one before
              // (none, a busy line, or another result) is a new answer.
              noteNeeded: function (previous, current) {
                return current !== null && current !== previous;
              },
              // Read once the patch is done, so a closing dialog has given
              // its opener the focus back first.
              noteTrigger: function () {
                var self = this;
                window.setTimeout(function () {
                  var active = document.activeElement;
                  var held = active && active !== document.body && !self.el.contains(active);
                  self.trigger = held ? active : self.lastAction;
                }, 0);
              },
              usable: function (el) {
                return !!el && el.isConnected && !this.el.contains(el) && !el.disabled &&
                  typeof el.focus === "function" && el.getClientRects().length > 0;
              },
              returnTarget: function () {
                var named = this.el.getAttribute("data-focus-return");
                var candidates = named ? Array.prototype.slice.call(document.querySelectorAll(named)) : [];
                candidates.push(this.trigger);
                for (var i = 0; i < candidates.length; i++) {
                  if (this.usable(candidates[i])) return candidates[i];
                }
                var fallback = this.el.getAttribute("data-focus-fallback");
                return fallback ? document.querySelector(fallback) : null;
              }
            };

            Hooks.PPImportDrop = {
              mounted: function () {
                var container = this.el;
                var input = container.querySelector("input[type='file']");
                var button = container.querySelector("[data-import-file-button]");

                if (button && input) {
                  button.addEventListener("click", function (e) {
                    e.preventDefault();
                    input.click();
                  });
                }

                function setDragging(active) {
                  if (active) {
                    container.classList.add("is-dragging");
                  } else {
                    container.classList.remove("is-dragging");
                  }
                }

                function hasFiles(event) {
                  var dt = event.dataTransfer;
                  if (!dt || !dt.types) return false;
                  for (var i = 0; i < dt.types.length; i++) {
                    if (dt.types[i] === "Files") return true;
                  }
                  return false;
                }

                this._onDragOver = function (event) {
                  if (!hasFiles(event)) return;
                  event.preventDefault();
                  setDragging(true);
                };
                this._onDragLeave = function (event) {
                  if (event.target !== container) return;
                  setDragging(false);
                };
                this._onDrop = function () { setDragging(false); };

                container.addEventListener("dragover", this._onDragOver);
                container.addEventListener("dragleave", this._onDragLeave);
                container.addEventListener("dragend", this._onDrop);
                container.addEventListener("drop", this._onDrop);
              },
              destroyed: function () {
                var container = this.el;
                if (this._onDragOver) container.removeEventListener("dragover", this._onDragOver);
                if (this._onDragLeave) container.removeEventListener("dragleave", this._onDragLeave);
                if (this._onDrop) {
                  container.removeEventListener("dragend", this._onDrop);
                  container.removeEventListener("drop", this._onDrop);
                }
              }
            };

            // Sprint 31 D6 (ADR-0062 §7; idea board I56 03): the dashboard's
            // edit mode in the browser. The layout being edited lives in the
            // LiveView, which validates every step; this hook only turns a
            // pointer's drag of a widget's handle on the wide grid (once the
            // dashboard is 660 px wide) into the grid cell under the widget's top-left corner
            // (`edit_place`), keeps the arrow keys and Delete on a handle from
            // scrolling or navigating (the handle's own `phx-keydown` sends
            // them), and puts the focus where the page says after a step
            // (`dashboard-edit-focus`), since a widget that moved in the
            // reading order is a moved element; a size pressed off that grid
            // carries `order: "reading"` (the S39 closing act).
            // A strip that scrolls sideways (the dashboard's period in the
            // compact class): a control the keyboard focuses is scrolled
            // whole into it, as far as it needs and no further (Sprint 31
            // closing act, Y4).
            Hooks.ScrollFocused = {
              mounted: function () {
                this._onFocusIn = function (event) {
                  if (event.target && event.target.scrollIntoView) {
                    event.target.scrollIntoView({ block: "nearest", inline: "nearest" });
                  }
                };
                this.el.addEventListener("focusin", this._onFocusIn);
              },
              destroyed: function () {
                this.el.removeEventListener("focusin", this._onFocusIn);
              }
            };

            // A list that shows a page at a time where there is no room for all
            // of it (`DipsTable`): a swipe across it presses the button of the
            // page beside, the drawn ones being a group of `aria-pressed`. A
            // finger that scrolls the page down moves more that way than across.
            Hooks.PageSwipe = {
              mounted: function () {
                var el = this.el;
                var from = null;
                this.onStart = function (event) {
                  from = event.touches.length === 1 ? event.touches[0] : null;
                };
                this.onEnd = function (event) {
                  var to = event.changedTouches[0];
                  var across = from && to ? to.clientX - from.clientX : 0;
                  var down = from && to ? to.clientY - from.clientY : 0;
                  from = null;
                  if (Math.abs(across) < 48 || Math.abs(across) < 2 * Math.abs(down)) return;
                  var pages = Array.from(el.querySelectorAll("[role='group'] > button")).filter(function (button) {
                    return button.getClientRects().length > 0;
                  });
                  var at = pages.findIndex(function (button) { return button.getAttribute("aria-pressed") === "true"; });
                  var next = pages[at + (across < 0 ? 1 : -1)];
                  if (at >= 0 && next) next.click();
                };
                el.addEventListener("touchstart", this.onStart, { passive: true });
                el.addEventListener("touchend", this.onEnd, { passive: true });
              },
              destroyed: function () {
                this.el.removeEventListener("touchstart", this.onStart);
                this.el.removeEventListener("touchend", this.onEnd);
              }
            };

            Hooks.DashboardEdit = {
              mounted: function () {
                var self = this;
                var el = this.el;
                var drag = null;
                var keys = ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Delete", "Backspace"];

                function handleOf(target) {
                  return target && target.closest ? target.closest("[data-role='edit-handle']") : null;
                }
                // The start of each track and its size, from the grid's
                // resolved columns or rows.
                function tracks(value, gap) {
                  var starts = [];
                  var at = 0;
                  String(value || "").split(" ").forEach(function (part) {
                    var size = parseFloat(part);
                    if (!isNaN(size)) { starts.push({ start: at, size: size }); at += size + gap; }
                  });
                  return starts;
                }
                // The grid's rows (Sprint 34 G1): each row a tile covers is a
                // unit of six tracks after a line named `unit`, a „Zeile“
                // row one track (`Widget.grid_rows/1`); the resolved
                // template names the lines, so a row is what lies between
                // two of them.
                function units(value) {
                  var starts = [];
                  var at = 0;
                  var parts = String(value || "").split("[unit]");
                  if (parts.length < 2) return null;
                  parts.slice(1).forEach(function (part) {
                    var size = 0;
                    var any = false;
                    part.trim().split(/\s+/).forEach(function (track) {
                      var px = parseFloat(track);
                      if (!isNaN(px)) { size += px; any = true; }
                    });
                    if (any) { starts.push({ start: at, size: size }); at += size; }
                  });
                  return starts;
                }
                // The 1-based track whose start is nearest `offset`; past the
                // last track, the rows go on at the last track's size.
                function nearest(list, offset, gap) {
                  if (!list.length) return 1;
                  var best = 1;
                  var bestDistance = Infinity;
                  for (var i = 0; i < list.length; i++) {
                    var distance = Math.abs(list[i].start - offset);
                    if (distance < bestDistance) { best = i + 1; bestDistance = distance; }
                  }
                  var last = list[list.length - 1];
                  var end = last.start + last.size + gap;
                  if (offset > end) best = list.length + 1 + Math.round((offset - end) / (last.size + gap));
                  return best;
                }

                // The focus after a step: the first of the ids the page
                // drew and shows (the compact class hides the handle, the
                // wide class the reorder buttons; Sprint 31 closing act, Y1).
                // Sprint 32 E2 (board 01 ③): the step's note stands under
                // the widget it acted on; after the focus moves, the note
                // is scrolled into the window as far as it needs, so a
                // click at the page's foot sees its answer.
                // Sprint 41 closing act (design critic, finding 5): the
                // full size's „Verkleinern“ keeps the focus the page gave
                // it while the item's reads land. A read that adds a
                // switch to the head („Tops und Flops“, „Datenqualität“)
                // moves the link in the DOM, which drops its focus to the
                // body; `updated` gives it back, until the operator
                // presses a key or a pointer (never a focus they moved).
                // Sprint 43 A2: a control marked `data-keep-scroll` is
                // replaced by what it opens in place (a category of
                // „Allokation und Drift“). Where the page stood when it was
                // pressed is kept by its id, and a focus that comes back to
                // it with `restore` puts the page there again.
                self._stood = {};
                this._onKeepScroll = function (event) {
                  var control = event.target && event.target.closest && event.target.closest("[data-keep-scroll]");
                  if (control && control.id) self._stood[control.id] = window.scrollY;
                };
                document.addEventListener("click", this._onKeepScroll, true);
                self._fullFocus = null;
                this.handleEvent("dashboard-edit-focus", function (payload) {
                  var ids = (payload && payload.ids) || [];
                  self._fullFocus = null;
                  for (var i = 0; i < ids.length; i++) {
                    var target = document.getElementById(ids[i]);
                    if (target && target.getClientRects().length > 0) {
                      target.focus({ preventScroll: true });
                      if (/^widget-full-close-/.test(target.id)) self._fullFocus = target.id;
                      if (payload.restore && self._stood[target.id] !== undefined) {
                        window.scrollTo({ top: self._stood[target.id], behavior: "instant" });
                        delete self._stood[target.id];
                        return;
                      }
                      var note = target.closest("[data-widget-kind]");
                      note = note && note.querySelector(".widget__note.is-shown");
                      (note || target).scrollIntoView({ block: "nearest", inline: "nearest" });
                      return;
                    }
                  }
                });
                this._onOperatorMove = function () { self._fullFocus = null; };
                document.addEventListener("keydown", this._onOperatorMove, true);
                document.addEventListener("pointerdown", this._onOperatorMove, true);

                this._onKeydown = function (event) {
                  if (handleOf(event.target) && keys.indexOf(event.key) !== -1) event.preventDefault();
                };
                // Ctrl+Z (⌘Z on a Mac) takes back the last step while the
                // edit mode is open, unless the focus is in a text field.
                this._onUndo = function (event) {
                  if (el.dataset.editing !== "true") return;
                  if (!(event.ctrlKey || event.metaKey) || event.shiftKey || event.altKey) return;
                  if (event.key !== "z" && event.key !== "Z") return;
                  var t = event.target;
                  if (t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName))) return;
                  event.preventDefault();
                  self.pushEvent("edit_undo", {});
                };
                window.addEventListener("keydown", this._onUndo);
                this._onPointerDown = function (event) {
                  var handle = handleOf(event.target);
                  if (!handle || el.dataset.editing !== "true" || event.button !== 0) return;
                  // Only where the dashboard draws the grid (its own width,
                  // not the window's; the owner's word of 2026-12-02).
                  if (tracks(getComputedStyle(el).gridTemplateColumns, 0).length !== 12) return;
                  var widget = handle.closest("[data-widget-kind]");
                  var rect = widget.getBoundingClientRect();
                  drag = {
                    handle: handle,
                    widget: widget,
                    x: event.clientX,
                    y: event.clientY,
                    dx: event.clientX - rect.left,
                    dy: event.clientY - rect.top,
                    moved: false
                  };
                  try { handle.setPointerCapture(event.pointerId); } catch (_) {}
                };
                this._onPointerMove = function (event) {
                  if (!drag) return;
                  var mx = event.clientX - drag.x;
                  var my = event.clientY - drag.y;
                  if (Math.abs(mx) + Math.abs(my) > 4) drag.moved = true;
                  if (!drag.moved) return;
                  drag.widget.classList.add("is-dragging");
                  drag.widget.style.transform = "translate(" + mx + "px, " + my + "px)";
                };
                this._onPointerUp = function (event) {
                  if (!drag) return;
                  var d = drag;
                  drag = null;
                  d.widget.classList.remove("is-dragging");
                  d.widget.style.transform = "";
                  if (!d.moved || event.type === "pointercancel") return;
                  var grid = el.getBoundingClientRect();
                  var style = getComputedStyle(el);
                  var colGap = parseFloat(style.columnGap) || 0;
                  var rowGap = parseFloat(style.rowGap) || 0;
                  var width = parseInt(getComputedStyle(d.widget).getPropertyValue("--widget-w"), 10) || 1;
                  var col = nearest(tracks(style.gridTemplateColumns, colGap), event.clientX - d.dx - grid.left, colGap);
                  var rows = units(style.gridTemplateRows) || tracks(style.gridTemplateRows, rowGap);
                  // Past the last row the rows go on at 7rem each.
                  if (rows.length) rows[rows.length - 1].size = Math.max(rows[rows.length - 1].size, 7 * (parseFloat(getComputedStyle(document.documentElement).fontSize) || 16));
                  var row = nearest(rows, event.clientY - d.dy - grid.top, rowGap);
                  col = Math.max(1, Math.min(col, 13 - width));
                  self.pushEvent("edit_place", {
                    item: d.handle.dataset.item,
                    col: col,
                    row: Math.max(1, row)
                  });
                  d.handle.focus();
                };

                // A size pressed where the dashboard draws no 12-column grid
                // says so (`phx-value-order="reading"`, read by LiveView's
                // click handler on the window, after this one), so the size
                // keeps the reading order there (the S39 closing act).
                this._onSizeClick = function (event) {
                  var size = event.target && event.target.closest ? event.target.closest("[data-role='edit-size']") : null;
                  if (!size) return;
                  if (tracks(getComputedStyle(el).gridTemplateColumns, 0).length === 12) size.removeAttribute("phx-value-order");
                  else size.setAttribute("phx-value-order", "reading");
                };

                el.addEventListener("click", this._onSizeClick);
                el.addEventListener("keydown", this._onKeydown);
                el.addEventListener("pointerdown", this._onPointerDown);
                el.addEventListener("pointermove", this._onPointerMove);
                el.addEventListener("pointerup", this._onPointerUp);
                el.addEventListener("pointercancel", this._onPointerUp);
              },
              updated: function () {
                var id = this._fullFocus;
                if (!id) return;
                if (!this.el.dataset.full) { this._fullFocus = null; return; }
                var active = document.activeElement;
                if (active && active !== document.body && document.contains(active)) return;
                var target = document.getElementById(id);
                if (target && target.getClientRects().length > 0) target.focus({ preventScroll: true });
              },
              destroyed: function () {
                var el = this.el;
                window.removeEventListener("keydown", this._onUndo);
                document.removeEventListener("click", this._onKeepScroll, true);
                document.removeEventListener("keydown", this._onOperatorMove, true);
                document.removeEventListener("pointerdown", this._onOperatorMove, true);
                el.removeEventListener("click", this._onSizeClick);
                el.removeEventListener("keydown", this._onKeydown);
                el.removeEventListener("pointerdown", this._onPointerDown);
                el.removeEventListener("pointermove", this._onPointerMove);
                el.removeEventListener("pointerup", this._onPointerUp);
                el.removeEventListener("pointercancel", this._onPointerUp);
              }
            };

            Hooks.ClassificationDnD = {
              mounted: function () {
                var self = this;
                var el = this.el;
                var selected = {};
                var anchor = null;
                var anchorList = null;

                function rows() { return el.querySelectorAll("[data-drag-security]"); }
                function selectedIds() {
                  var ids = [];
                  for (var k in selected) { if (selected[k]) ids.push(parseInt(k, 10)); }
                  return ids;
                }
                function clearSelection() { selected = {}; anchor = null; anchorList = null; }
                function classificationId() {
                  return parseInt(el.getAttribute("data-classification"), 10);
                }
                function prune() {
                  var present = {};
                  var r = rows();
                  for (var i = 0; i < r.length; i++) {
                    present[r[i].getAttribute("data-drag-security")] = true;
                  }
                  for (var k in selected) { if (!present[k]) delete selected[k]; }
                }
                function refresh() {
                  var r = rows();
                  for (var i = 0; i < r.length; i++) {
                    var id = r[i].getAttribute("data-drag-security");
                    if (selected[id]) r[i].classList.add("is-selected");
                    else r[i].classList.remove("is-selected");
                  }
                  var count = selectedIds().length;
                  var bar = el.querySelector("[data-select-toolbar]");
                  if (bar) {
                    var label = bar.querySelector("[data-selected-count]");
                    if (label) label.textContent = String(count);
                    if (count > 0) bar.removeAttribute("hidden");
                    else bar.setAttribute("hidden", "");
                  }
                }
                function selectRange(list, fromId, toId) {
                  var r = list.querySelectorAll("[data-drag-security]");
                  var ids = [];
                  for (var i = 0; i < r.length; i++) {
                    ids.push(r[i].getAttribute("data-drag-security"));
                  }
                  var a = ids.indexOf(String(fromId));
                  var b = ids.indexOf(String(toId));
                  if (a === -1 || b === -1) { selected[toId] = true; return; }
                  var lo = Math.min(a, b);
                  var hi = Math.max(a, b);
                  for (var j = lo; j <= hi; j++) selected[ids[j]] = true;
                }
                function dispatch(zone, ids) {
                  var cid = parseInt(zone.getAttribute("data-classification"), 10);
                  if (zone.getAttribute("data-drop-kind") === "unassign") {
                    self.pushEvent("unassign_many", { security_ids: ids, classification_id: cid });
                  } else {
                    self.pushEvent("assign_securities", {
                      security_ids: ids,
                      classification_id: cid,
                      category_id: parseInt(zone.getAttribute("data-category"), 10)
                    });
                  }
                }

                this._refreshState = function () { prune(); refresh(); };

                this._onClick = function (event) {
                  if (!event.target.closest) return;
                  if (event.target.closest("[data-no-toggle]")) {
                    // Keep summary action buttons from toggling the <details> folder.
                    event.preventDefault();
                  }
                  if (event.target.closest("[data-move-selected]")) {
                    var sel = el.querySelector("[data-move-target]");
                    var categoryId = sel ? parseInt(sel.value, 10) : NaN;
                    var ids = selectedIds();
                    if (ids.length && !isNaN(categoryId)) {
                      self.pushEvent("assign_securities", {
                        security_ids: ids,
                        classification_id: classificationId(),
                        category_id: categoryId
                      });
                      clearSelection();
                      refresh();
                    }
                    return;
                  }
                  var unassignButton = event.target.closest("[data-unassign-selected]");
                  if (unassignButton) {
                    var uids = selectedIds();
                    if (uids.length) {
                      self.pushEvent("unassign_many", {
                        security_ids: uids,
                        classification_id: classificationId()
                      });
                      clearSelection();
                      refresh();
                    }
                    return;
                  }
                  if (event.target.closest("[data-clear-selection]")) {
                    clearSelection();
                    refresh();
                    return;
                  }

                  var row = event.target.closest("[data-drag-security]");
                  if (!row || !el.contains(row)) return;
                  if (event.target.closest("a, input, select")) return;
                  var rid = row.getAttribute("data-drag-security");
                  var list = row.parentNode;
                  if (event.shiftKey && anchor && anchorList === list) {
                    selectRange(list, anchor, rid);
                  } else {
                    if (selected[rid]) delete selected[rid];
                    else selected[rid] = true;
                    anchor = rid;
                    anchorList = list;
                  }
                  refresh();
                };

                this._onDragStart = function (event) {
                  var row = event.target.closest
                    ? event.target.closest("[data-drag-security]")
                    : null;
                  if (!row) return;
                  var rid = row.getAttribute("data-drag-security");
                  if (!selected[rid]) {
                    selected[rid] = true;
                    anchor = rid;
                    anchorList = row.parentNode;
                    refresh();
                  }
                  event.dataTransfer.setData("text/plain", selectedIds().join(","));
                  event.dataTransfer.effectAllowed = "move";
                };
                this._onDragOver = function (event) {
                  var zone = event.target.closest
                    ? event.target.closest("[data-dropzone]")
                    : null;
                  if (!zone) return;
                  event.preventDefault();
                  event.dataTransfer.dropEffect = "move";
                  zone.classList.add("is-dropping");
                };
                this._onDragLeave = function (event) {
                  var zone = event.target.closest
                    ? event.target.closest("[data-dropzone]")
                    : null;
                  if (zone) zone.classList.remove("is-dropping");
                };
                this._onDrop = function (event) {
                  var zone = event.target.closest
                    ? event.target.closest("[data-dropzone]")
                    : null;
                  if (!zone) return;
                  event.preventDefault();
                  zone.classList.remove("is-dropping");
                  var ids = selectedIds();
                  if (!ids.length) return;
                  dispatch(zone, ids);
                  clearSelection();
                  refresh();
                };

                el.addEventListener("click", this._onClick);
                el.addEventListener("dragstart", this._onDragStart);
                el.addEventListener("dragover", this._onDragOver);
                el.addEventListener("dragleave", this._onDragLeave);
                el.addEventListener("drop", this._onDrop);
                refresh();
              },
              updated: function () {
                if (this._refreshState) this._refreshState();
              },
              destroyed: function () {
                var el = this.el;
                el.removeEventListener("click", this._onClick);
                el.removeEventListener("dragstart", this._onDragStart);
                el.removeEventListener("dragover", this._onDragOver);
                el.removeEventListener("dragleave", this._onDragLeave);
                el.removeEventListener("drop", this._onDrop);
              }
            };

            // A browser that blocks site data throws on the first read of
            // window.localStorage or window.sessionStorage (#1439), and
            // LiveSocket reads both as it is built: a throw there and the
            // page never connects. It gets the browser's storage when the
            // browser allows it, and otherwise a store that keeps its values
            // for this page alone.
            function siteStorage(name) {
              try {
                if (window[name]) return window[name];
              } catch (_) {}
              var kept = {};
              return {
                getItem: function (k) {
                  return Object.prototype.hasOwnProperty.call(kept, k) ? kept[k] : null;
                },
                setItem: function (k, v) { kept[k] = String(v); },
                removeItem: function (k) { delete kept[k]; }
              };
            }

            var liveSocket = new LiveView.LiveSocket("/live", Phoenix.Socket, {
              hooks: Hooks,
              params: { _csrf_token: csrfToken },
              localStorage: siteStorage("localStorage"),
              sessionStorage: siteStorage("sessionStorage")
            });

            window.addEventListener("phx:copy-to-clipboard", function (event) {
              var text = event.detail && event.detail.text;
              if (!text) return;

              function fallbackCopy() {
                try {
                  var area = document.createElement("textarea");
                  area.value = text;
                  area.setAttribute("readonly", "");
                  area.style.position = "absolute";
                  area.style.left = "-9999px";
                  document.body.appendChild(area);
                  area.select();
                  document.execCommand("copy");
                  document.body.removeChild(area);
                } catch (_) {}
              }

              if (navigator.clipboard && navigator.clipboard.writeText) {
                try {
                  var promise = navigator.clipboard.writeText(text);
                  if (promise && typeof promise.then === "function") {
                    promise.then(function () {}, fallbackCopy);
                    return;
                  }
                } catch (_) {}
              }

              fallbackCopy();
            });

            // Long background actions (price sync, logo lookup) ask the OS to
            // notify when they finish — but only if the tab is in the
            // background, since the on-page feedback covers the visible case.
            window.Portfolixir.ensureNotifyPermission = function () {
              try {
                if ("Notification" in window && Notification.permission === "default") {
                  Notification.requestPermission();
                }
              } catch (_) {}
            };

            window.Portfolixir.osNotify = function (detail) {
              try {
                if (!("Notification" in window)) return;
                if (Notification.permission !== "granted") return;
                if (!document.hidden) return;
                var title = (detail && detail.title) || "Portfolixir";
                var note = new Notification(title, {
                  body: (detail && detail.body) || "",
                  tag: (detail && detail.tag) || "portfolixir"
                });
                note.onclick = function () {
                  window.focus();
                  note.close();
                };
              } catch (_) {}
            };

            window.addEventListener("phx:os-notify", function (event) {
              window.Portfolixir.osNotify(event.detail || {});
            });

            // A result that answers a click whose control left the page with
            // it (#920: a row action on a security deleted or merged away
            // meanwhile; the menu item went with the row and the focus fell
            // to <body>). The server names the result slot; it is scrolled
            // to the top of the window — below the sticky top bar, by its
            // `scroll-margin-top` — and takes the focus without a second
            // scroll. Never <body> (WCAG 2.4.3). The classification screen
            // asks the same for a plan write's answer, which lands far above
            // "Save plan" (#945, the closing act of PR γ). A form submit's
            // reply gives the focus back to the submit button after its
            // events are dispatched, so the move waits for the next task.
            // `first` names candidates by a selector instead, of which the
            // first one drawn is meant: a history row's control in the table
            // or in the phone's list (issue 1517). `block: "nearest"` leaves
            // the page where it is while the target is in the window.
            // `arrival` is a page that scrolls to the section its address
            // named once its reads have landed (#1620): not under the hands
            // of somebody who has begun to use it.
            var inUse = false;
            ["wheel", "touchstart", "keydown", "pointerdown"].forEach(function (type) {
              window.addEventListener(type, function () { inUse = true; }, { passive: true, capture: true });
            });
            window.addEventListener("phx:focus-into-view", function (event) {
              var detail = event.detail || {};
              if (detail.arrival && inUse) return;
              window.setTimeout(function () {
                var target = detail.id ? document.getElementById(detail.id) :
                  Array.prototype.find.call(
                    detail.first ? document.querySelectorAll(detail.first) : [],
                    function (candidate) { return candidate.getClientRects().length > 0; }
                  );
                if (!target || typeof target.focus !== "function") return;
                target.scrollIntoView({ block: detail.block || "start" });
                target.focus({ preventScroll: true });
              }, 0);
            });

            // Content-Security-Policy (#382): the pages carry no inline event
            // handlers. The controls that used to call into window.Portfolixir
            // from an inline click attribute say what they want with a data
            // attribute and are served by these two listeners; both sit on the
            // document, so they run ahead of LiveView's own window listeners.
            document.addEventListener("click", function (event) {
              var target = event.target;
              if (!target || !target.closest) { return; }

              var exportButton = target.closest("[data-chart-export]");
              if (exportButton) {
                window.Portfolixir.exportChart(exportButton, exportButton.getAttribute("data-chart-export"));
              }

              if (target.closest("[data-notify-permission]")) {
                window.Portfolixir.ensureNotifyPermission();
              }

              // A control inside a clickable row (the quick-assign form in the
              // securities list) keeps its click to itself.
              if (target.closest("[data-swallow-click]")) {
                event.stopPropagation();
              }
            });

            // A phx-change form with no phx-submit would be submitted natively
            // on Enter (LiveView's external-submit path); data-no-submit keeps
            // it on the page, the way the inline return-false handler used to.
            document.addEventListener("submit", function (event) {
              var form = event.target;
              if (form && form.matches && form.matches("[data-no-submit]")) {
                event.preventDefault();
                event.stopPropagation();
              }
            }, true);

            liveSocket.connect();
            window.liveSocket = liveSocket;
          })();
        </script>
        <script id="theme-control-script" nonce={@csp_nonce}>
          (function () {
            var allowedModes = ["system", "light", "dark"];
            var allowedAccents = ["violet", "teal", "coral"];

            // Every storage read and write in try/catch, ColumnPrefs' rule
            // (#1439): a browser that blocks site data throws on the first
            // read of window.localStorage. A choice then holds for the page
            // it was made on, and the controls mark what the page shows.
            function readStored(key) {
              try {
                return window.localStorage && window.localStorage.getItem(key);
              } catch (_) {
                return null;
              }
            }

            function store(key, value) {
              try {
                if (window.localStorage) window.localStorage.setItem(key, value);
              } catch (_) {}
            }

            function currentMode() {
              var stored = readStored("portfolixir-theme");
              if (allowedModes.indexOf(stored) !== -1) return stored;
              var shown = document.documentElement.dataset.theme;
              return allowedModes.indexOf(shown) === -1 ? "system" : shown;
            }

            function currentAccent() {
              var stored = readStored("portfolixir-accent");
              if (allowedAccents.indexOf(stored) !== -1) return stored;
              var shown = document.documentElement.dataset.accent;
              return allowedAccents.indexOf(shown) === -1 ? "violet" : shown;
            }

            function applyTheme(mode) {
              if (allowedModes.indexOf(mode) === -1) {
                mode = "system";
              }

              store("portfolixir-theme", mode);

              document.documentElement.dataset.theme = mode;
              syncControls(mode);
            }

            function applyAccent(accent) {
              if (allowedAccents.indexOf(accent) === -1) {
                accent = "violet";
              }

              store("portfolixir-accent", accent);

              document.documentElement.dataset.accent = accent;
              syncAccentControls(accent);
            }

            function syncControls(mode) {
              document.querySelectorAll("[data-theme-control]").forEach(function (container) {
                container.dataset.currentTheme = mode;
              });

              document.querySelectorAll("[data-theme-control] [data-theme-choice]").forEach(function (control) {
                var active = control.dataset.themeChoice === mode;
                control.classList.toggle("is-active", active);
                control.setAttribute("aria-pressed", active ? "true" : "false");
              });
            }

            function syncAccentControls(accent) {
              document.querySelectorAll("[data-accent-control]").forEach(function (container) {
                container.dataset.currentAccent = accent;
              });

              document.querySelectorAll("[data-accent-control] [data-accent-choice]").forEach(function (control) {
                var active = control.dataset.accentChoice === accent;
                control.classList.toggle("is-active", active);
                control.setAttribute("aria-pressed", active ? "true" : "false");
              });
            }

            document.addEventListener("click", function (event) {
              var control = event.target && event.target.closest("[data-theme-choice]");

              if (control) {
                applyTheme(control.dataset.themeChoice);

                var menu = control.closest("details");
                if (menu) {
                  menu.removeAttribute("open");
                }

                return;
              }

              var accentControl = event.target && event.target.closest("[data-accent-choice]");

              if (accentControl) {
                applyAccent(accentControl.dataset.accentChoice);

                var accentMenu = accentControl.closest("details");
                if (accentMenu) {
                  accentMenu.removeAttribute("open");
                }

                return;
              }

              if (event.target && !event.target.closest("[data-theme-control]")) {
                document.querySelectorAll("[data-theme-control][open]").forEach(function (menu) {
                  menu.removeAttribute("open");
                });
              }

              if (event.target && !event.target.closest("[data-accent-control]")) {
                document.querySelectorAll("[data-accent-control][open]").forEach(function (menu) {
                  menu.removeAttribute("open");
                });
              }
            });

            document.addEventListener("DOMContentLoaded", function () {
              syncControls(currentMode());
              syncAccentControls(currentAccent());
            });
            document.addEventListener("phx:update", function () {
              syncControls(currentMode());
              syncAccentControls(currentAccent());
            });
          })();
        </script>
      </body>
    </html>
    """
  end
end
