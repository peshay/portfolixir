defmodule PortfolixirWeb.AppShell do
  @moduledoc "Application shell: top bar, navigation, and page chrome."
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Input.Text
  alias PortfolixirWeb.LiveMenu
  alias PortfolixirWeb.PageAddress
  alias PortfolixirWeb.StoredText

  attr(:current_path, :string, default: "/")

  # The page's own address, path and query, as its last `handle_params`
  # saw it (`PortfolixirWeb.PrivacyMode.on_mount/4` keeps it in
  # `@page_address`): the privacy switch links back to it, so switching
  # keeps a tab, the filters and a comparison. `current_path` names the
  # section, not the address.
  attr(:page_address, :string, default: nil)
  attr(:page_title, :string, default: nil)
  attr(:page_subtitle, :string, default: nil)
  attr(:main_class, :any, default: "app-main--workspace")
  # Sprint 31 D7 (ADR-0022's amendment, point 5; planning board 01 ④): on a
  # dashboard the title is also the dashboard switcher („Überblick ▾“),
  # which the compact and the short-wide window show in place of the
  # plain title.
  attr(:switcher, :boolean, default: false)
  slot(:inner_block, required: true)

  def shell(assigns) do
    assigns = assign(assigns, :groups, nav_groups(LiveMenu.entries()))

    ~H"""
    <div id="app-shell" class="app-shell">
      <input
        id="app-sidebar-toggle"
        class="sidebar-toggle-control"
        type="checkbox"
        phx-update="ignore"
        phx-hook="SidebarRail"
        aria-label={gettext("Toggle navigation")}
      />

      <aside id="app-sidebar" class="app-sidebar" aria-label={gettext("Application navigation")}>
        <a class="brand" href="/" aria-label="Portfolixir">
          <span class="brand-logo" aria-hidden="true">
            <img class="brand-mark brand-mark-light" src="/images/logo-mark-light.svg" alt="" />
            <img class="brand-mark brand-mark-dark" src="/images/logo-mark-dark.svg" alt="" />
          </span>
          <span class="brand-wordmark">Portfolixir</span>
        </a>

        <nav class="primary-nav" aria-label={gettext("Primary navigation")}>
          <%= for group <- @groups do %>
            <%!-- A group named by its title, so a screen reader says which
                 group a link is in (Sprint 31 closing act, the a11y lens). --%>
            <div
              class={["nav-group", "nav-group--#{group.key}", group[:quiet] && "nav-group--quiet"]}
              role="group"
              aria-labelledby={"nav-group-#{group.key}-title"}
            >
              <div class="nav-group-head"><span id={"nav-group-#{group.key}-title"}><%= group.title %></span></div>

              <%= for item <- group.items do %>
                <a
                  id={item.id}
                  class={["nav-link", nav_current?(@current_path, item) && "is-active"]}
                  href={item.href}
                  aria-current={if nav_current?(@current_path, item), do: "page", else: nil}
                >
                  <span class="nav-marker" aria-hidden="true"></span>
                  <span class="nav-ico" aria-hidden="true"><%= nav_icon(item[:icon]) %></span>
                  <span class="nav-label"><%= nav_label(item) %></span>
                  <span :if={item[:badge]} class="nav-badge"><%= item.badge %></span>
                </a>
              <% end %>
            </div>
          <% end %>
        </nav>

        <a :if={PortfolixirWeb.UiAuth.enabled?()} id="sidebar-logout" class="nav-link sidebar-logout" href="/logout">
          <span class="nav-marker" aria-hidden="true"></span>
          <span class="nav-ico" aria-hidden="true"><%= nav_icon(:logout) %></span>
          <span class="nav-label"><%= gettext("Log out") %></span>
        </a>

        <.version_foot version={Portfolixir.BuildVersion.current()} />
      </aside>

      <label class="sidebar-backdrop" for="app-sidebar-toggle" aria-hidden="true"></label>

      <div class="app-frame">
        <header class="topbar">
          <label class="sidebar-toggle" for="app-sidebar-toggle" aria-label={gettext("Open navigation")}>
            <span class="burger-bars" aria-hidden="true"></span>
          </label>

          <div class="topbar-primary">
            <a class="topbar-brand" href="/" aria-label="Portfolixir">
              <span class="brand-logo" aria-hidden="true">
                <img class="topbar-mark brand-mark-light" src="/images/logo-mark-light.svg" alt="" />
                <img class="topbar-mark brand-mark-dark" src="/images/logo-mark-dark.svg" alt="" />
              </span>
              <span>Portfolixir</span>
            </a>

            <div class="topbar-page" aria-live="polite">
              <%= if @page_title do %>
                <%!-- Focusable by script (tabindex -1): the page a dashboard's
                     delete opens puts the focus here where the switcher is
                     not drawn (the S34 closing act). --%>
                <h1 id="app-topbar-title" class={@switcher && "has-switcher"} tabindex="-1">
                  <span class="topbar-title-text"><%= @page_title %></span>
                  <button
                    :if={@switcher}
                    id="app-topbar-switcher"
                    type="button"
                    class="topbar-switcher"
                    popovertarget="dashboard-switcher"
                    aria-label={gettext("%{title}, switch dashboard", title: @page_title)}
                  >
                    <span class="topbar-switcher__name"><%= @page_title %></span>
                    <span class="topbar-switcher__caret" aria-hidden="true">▾</span>
                  </button>
                </h1>
              <% end %>
              <%= if @page_subtitle do %>
                <p id="app-topbar-subtitle"><%= @page_subtitle %></p>
              <% end %>
            </div>
          </div>

          <div class="topbar-controls" aria-label={gettext("Display preferences")}>
            <a
              id="privacy-mode"
              class={["privacy-toggle", privacy_on?() && "is-active"]}
              href={PortfolixirWeb.PrivacyMode.toggle_href(@page_address, @current_path, privacy_on?())}
              role="button"
              aria-pressed={if privacy_on?(), do: "true", else: "false"}
              title={gettext("Hide amounts")}
              data-privacy-mode={if privacy_on?(), do: "on", else: "off"}
            >
              <.icon :if={privacy_on?()} name={:eye_off} size={16} class="theme-svg-icon" />
              <.icon :if={!privacy_on?()} name={:eye} size={16} class="theme-svg-icon" />
              <span class="visually-hidden"><%= gettext("Hide amounts") %></span>
            </a>

            <details id="theme-mode" class="theme-menu" aria-label={gettext("Theme")} data-theme-control>
              <summary class="theme-menu-trigger" title={gettext("Theme")}>
                <span
                  class="theme-current-icon theme-current-icon-system"
                  data-current-theme-icon="system"
                  aria-hidden="true"
                >
                  <.icon name={:monitor} size={16} class="theme-svg-icon" />
                </span>
                <span
                  class="theme-current-icon theme-current-icon-light"
                  data-current-theme-icon="light"
                  aria-hidden="true"
                >
                  <.icon name={:sun} size={16} class="theme-svg-icon" />
                </span>
                <span
                  class="theme-current-icon theme-current-icon-dark"
                  data-current-theme-icon="dark"
                  aria-hidden="true"
                >
                  <.icon name={:moon} size={16} class="theme-svg-icon" />
                </span>
                <span class="visually-hidden"><%= gettext("Theme") %></span>
              </summary>

              <div class="theme-menu-list" role="group" aria-label={gettext("Theme")}>
                <%= for mode <- theme_modes() do %>
                  <button
                    type="button"
                    class={["theme-choice", mode.value == "system" && "is-active"]}
                    data-theme-choice={mode.value}
                    data-theme-icon={mode.icon_name}
                    aria-label={mode.label}
                    aria-pressed={if mode.value == "system", do: "true", else: "false"}
                    title={mode.label}
                  >
                    <.icon name={mode.icon} size={16} class="theme-svg-icon" />
                    <span class="visually-hidden"><%= mode.label %></span>
                  </button>
                <% end %>
              </div>
            </details>

            <details
              id="accent-color"
              class="accent-menu"
              aria-label={gettext("Accent color")}
              data-accent-control
            >
              <summary class="accent-menu-trigger" title={gettext("Accent color")}>
                <span class="accent-current-dot accent-current-dot-violet" aria-hidden="true"></span>
                <span class="accent-current-dot accent-current-dot-teal" aria-hidden="true"></span>
                <span class="accent-current-dot accent-current-dot-coral" aria-hidden="true"></span>
                <span class="visually-hidden"><%= gettext("Accent color") %></span>
              </summary>

              <div class="accent-menu-list" role="group" aria-label={gettext("Accent color")}>
                <%= for accent <- accent_colors() do %>
                  <button
                    type="button"
                    class={["accent-choice", accent.value == "violet" && "is-active"]}
                    data-accent-choice={accent.value}
                    aria-label={accent.label}
                    aria-pressed={if accent.value == "violet", do: "true", else: "false"}
                    title={accent.label}
                  >
                    <span class={"accent-dot accent-dot-#{accent.value}"} aria-hidden="true"></span>
                    <span class="visually-hidden"><%= accent.label %></span>
                  </button>
                <% end %>
              </div>
            </details>

            <nav class="locale-switcher" aria-label={gettext("Language")}>
              <%= for locale <- [{"en", "EN"}, {"de", "DE"}] do %>
                <a
                  id={"locale-#{elem(locale, 0)}"}
                  class={["locale-link", current_locale() == elem(locale, 0) && "is-active"]}
                  href={locale_href(@page_address, @current_path, elem(locale, 0))}
                  hreflang={elem(locale, 0)}
                  aria-label={locale_label(elem(locale, 0))}
                  aria-current={if current_locale() == elem(locale, 0), do: "true", else: nil}
                >
                  <%= elem(locale, 1) %>
                </a>
              <% end %>
            </nav>
          </div>
        </header>

        <%!-- A page without its live connection says so here: the layout's
             `connection-line-script` writes the words into the region after
             five seconds and takes them out again. The server never fills it,
             so the region is there, empty, before its words (#1119's rule). --%>
        <p
          id="connection-line"
          class="connection-line"
          role="status"
          phx-update="ignore"
          data-words={gettext("No connection to the server. The figures load once it is back.")}
        ></p>

        <main class={["app-main", @main_class]}>
          <%= render_slot(@inner_block) %>
        </main>
      </div>

      <.tab_bar current_path={@current_path} groups={@groups} />
      <.dashboard_switcher :if={@switcher} current_path={@current_path} groups={@groups} />
    </div>
    """
  end

  # --- Sprint 31 D7 begin ---
  attr(:current_path, :string, required: true)
  attr(:groups, :list, required: true)

  # The compact window's tab bar (ADR-0022's amendment, point 5; ADR-0062
  # §6; planning board 01 ④): „Dashboards“ (the first dashboard; the title
  # switches between them), „Wertpapiere“, „Nachrichten“, and „Mehr“, a
  # sheet with the rest of „Entdecken“ and all of „Pflege“. CSS shows it
  # under 600 px as a bar at the foot and in a short window wider than tall
  # as a rail at the side, by the window's width and height, never the
  # device; elsewhere the sidebar is the menu. The sheet is a native
  # popover: it opens and closes without a script and Esc closes it.
  defp tab_bar(assigns) do
    assigns =
      assign(assigns,
        more: more_groups(assigns.groups),
        tab: tab(assigns.current_path, assigns.groups)
      )

    ~H"""
    <nav id="app-tabbar" class="app-tabbar" aria-label={gettext("Sections")}>
      <a
        id="tab-dashboards"
        class={["app-tab", @tab == :dashboards && "is-active"]}
        href="/"
        aria-current={if @tab == :dashboards, do: "page"}
      >
        <span class="app-tab__ico" aria-hidden="true"><%= nav_icon(:dashboard) %></span>
        <span class="app-tab__label"><%= gettext("Dashboards") %></span>
      </a>
      <a
        id="tab-securities"
        class={["app-tab", @tab == :securities && "is-active"]}
        href="/securities"
        aria-current={if @tab == :securities, do: "page"}
      >
        <span class="app-tab__ico" aria-hidden="true"><%= nav_icon(:layers) %></span>
        <span class="app-tab__label"><%= gettext("Securities") %></span>
      </a>
      <a
        id="tab-news"
        class={["app-tab", @tab == :news && "is-active"]}
        href="/news"
        aria-current={if @tab == :news, do: "page"}
      >
        <span class="app-tab__ico" aria-hidden="true"><%= nav_icon(:newspaper) %></span>
        <span class="app-tab__label"><%= gettext("News") %></span>
      </a>
      <button
        id="tab-more"
        type="button"
        class={["app-tab", @tab == :more && "is-active"]}
        popovertarget="app-more"
      >
        <span class="app-tab__ico" aria-hidden="true"><%= nav_icon(:ellipsis) %></span>
        <span class="app-tab__label"><%= gettext("More") %></span>
      </button>
    </nav>

    <div id="app-more" class="app-sheet app-more" popover aria-labelledby="app-more-title">
      <h2 id="app-more-title" class="app-sheet__title"><%= gettext("More") %></h2>
      <section :for={group <- @more} class="app-sheet__group">
        <h3><%= group.title %></h3>
        <a
          :for={item <- group.items}
          class={["app-sheet__link", nav_current?(@current_path, item) && "is-active"]}
          href={item.href}
          aria-current={if nav_current?(@current_path, item), do: "page"}
        >
          <span class="app-sheet__ico" aria-hidden="true"><%= nav_icon(item[:icon]) %></span>
          <span><%= item.label %></span>
        </a>
      </section>
      <%!-- Where the bar or the rail is the menu, „Mehr“ is the only way to
           the logout, so it ends with it on the sidebar's own condition: a
           UI password is configured (Sprint 31 UAT, finding 1). --%>
      <a
        :if={PortfolixirWeb.UiAuth.enabled?()}
        id="more-logout"
        class="app-sheet__link app-sheet__logout"
        href="/logout"
      >
        <span class="app-sheet__ico" aria-hidden="true"><%= nav_icon(:logout) %></span>
        <span><%= gettext("Log out") %></span>
      </a>
    </div>
    """
  end

  attr(:current_path, :string, required: true)
  attr(:groups, :list, required: true)

  # The dashboard switcher the title opens (planning board 01 ④, „Überblick
  # ▾“): the menu's „Dashboards“ group as a sheet.
  defp dashboard_switcher(assigns) do
    assigns = assign(assigns, :items, Enum.find(assigns.groups, &(&1.key == "dashboards")).items)

    ~H"""
    <div
      id="dashboard-switcher"
      class="app-sheet dashboard-switcher"
      popover
      aria-labelledby="dashboard-switcher-title"
    >
      <h2 id="dashboard-switcher-title" class="app-sheet__title"><%= gettext("Dashboards") %></h2>
      <a
        :for={item <- @items}
        class={["app-sheet__link", nav_current?(@current_path, item) && "is-active"]}
        href={item.href}
        aria-current={if nav_current?(@current_path, item), do: "page"}
      >
        <span class="app-sheet__ico" aria-hidden="true"><%= nav_icon(item[:icon]) %></span>
        <span><%= nav_label(item) %></span>
        <span :if={item[:badge]} class="nav-badge"><%= item.badge %></span>
      </a>
    </div>
    """
  end

  # „Mehr“: „Entdecken“ without the two pages the bar holds, and „Pflege“.
  defp more_groups(groups) do
    groups
    |> Enum.filter(&(&1.key in ["discover", "maintenance"]))
    |> Enum.map(fn group ->
      %{group | items: Enum.reject(group.items, &(&1.id in ["nav-securities", "nav-news"]))}
    end)
  end

  # The tab the page belongs to: Dashboards for a dashboard entry's page,
  # Wertpapiere and Nachrichten for theirs, „Mehr“ for any page of the
  # sheet.
  defp tab(path, groups) do
    current =
      Enum.find_value(groups, fn group ->
        case Enum.find(group.items, &nav_current?(path, &1)) do
          nil -> nil
          item -> {group.key, item.id}
        end
      end)

    case current do
      {"dashboards", _id} -> :dashboards
      {_group, "nav-securities"} -> :securities
      {_group, "nav-news"} -> :news
      {_group, _id} -> :more
      nil -> nil
    end
  end

  # A stored dashboard's name is the operator's text, isolated.
  defp nav_label(%{stored: true, label: label}), do: StoredText.bdi(label)
  defp nav_label(%{label: label}), do: label
  # --- Sprint 31 D7 end ---

  # --- Sprint 28 V2 begin ---
  attr(:version, Portfolixir.BuildVersion, required: true)

  @doc """
  The sidebar's foot (FR-55, board `ux-design-2026-11-08-sprint28/04-version`):
  a small label "Version" over the value in monospace, a hairline above. A
  release links its release notes, a build (branch · short hash · the commit
  date in the page's language) its commit, both in a new tab with no
  referrer; unknown is italic and links nothing. The link is one the operator
  follows: the page loads nothing from GitHub. On a phone the sidebar is the
  menu sheet, so the foot sits at its bottom.
  """
  def version_foot(assigns) do
    ~H"""
    <div id="sidebar-version" class="sidebar-version">
      <span class="sidebar-version__label"><%= gettext("Version") %></span>
      <a
        :if={@version.url}
        class="sidebar-version__text"
        href={@version.url}
        title={version_link_title(@version)}
        rel="noopener noreferrer"
        target="_blank"
      ><%= version_text(@version) %><span class="sidebar-version__ext" aria-hidden="true">↗</span></a>
      <span :if={!@version.url} class="sidebar-version__text sidebar-version__unknown">
        <%= gettext("unknown") %>
      </span>
    </div>
    """
  end

  defp version_link_title(%{kind: :release}), do: gettext("Release notes on GitHub")
  defp version_link_title(_version), do: gettext("Commit on GitHub")

  defp version_text(%{kind: :build} = version) do
    [
      version.branch,
      Portfolixir.BuildVersion.short(version.commit),
      PortfolixirWeb.Format.date(version.date)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end

  defp version_text(version), do: version.value
  # --- Sprint 28 V2 end ---

  @doc """
  The area tab bar (ADR-0022): sub-navigation inside a task area, e.g. the
  Wealth tabs (Holdings · Allocation & targets · Income) or the Transactions
  tabs (History · Import). Plain links so switching works without JS.

  Design language (issue 668, DESIGN.md → Components → Tabs): first-level
  tabs carry an aria-hidden icon plus a real-text label; the icon vocabulary
  is shared with the navigation (a tab for the sidebar's own destination uses
  the sidebar's glyph, and no glyph carries a second meaning). The nesting
  level is carried structurally via `data-tab-level` because the icon
  presence alone is a sighted-only cue (H5, accessibility review 2026-08-05).
  The label element reserves its bold width (UX-DR18) via `data-label`.
  """
  attr(:tabs, :list, required: true)
  # --- S28 N7 begin ---
  # Tabs of one LiveView (the news page) patch the address instead of
  # loading the page anew; the markup is the same.
  attr(:id, :string, default: "area-tabs")
  attr(:patch, :boolean, default: false)
  # --- S28 N7 end ---

  def area_tabs(assigns) do
    ~H"""
    <nav
      id={@id}
      class="area-tabs"
      data-role="area-tabs"
      phx-hook="AreaTabs"
      data-tab-level="1"
      aria-label={gettext("Section tabs")}
    >
      <.link
        :for={tab <- @tabs}
        href={if !@patch, do: tab.href}
        patch={if @patch, do: tab.href}
        class={["area-tab", tab.current && "is-active"]}
        aria-current={if tab.current, do: "page", else: nil}
      >
        <span :if={tab[:icon]} class="area-tab__icon" aria-hidden="true">
          <.icon name={tab.icon} size={14} />
        </span>
        <span class="area-tab__label" data-label={tab.label}><%= tab.label %></span>
      </.link>
    </nav>
    """
  end

  # Tab icons (issue 668): shared vocabulary with the navigation. Holdings
  # reuses the sidebar Wealth glyph (same destination /portfolio), History the
  # sidebar Transactions glyph (same destination /transactions); the rest are
  # otherwise-unused glyphs so no glyph carries a second meaning (UX-DR16).
  @doc """
  The Wealth area's tabs (ADR-0022); `current` marks the active one. A tab
  that became a starter dashboard (Sprint 32 W5; ADR-0062's amendment of
  2026-11-25, point 7) leads to that dashboard where one is stored — the
  first in the menu's order that the boot copied from its template — and
  to its page otherwise; the tabs not yet passed lead to their pages.
  While the ledger holds no booking every tab leads to its page: a
  dashboard then draws only the first-run wizard, and the pages of
  „Steuern“, „Prognosen“ and „Risiko“ show statements, predictions and
  rules that need no booking (Sprint 42 closing act, lens 2 F2).
  """
  def wealth_tabs(current) do
    current
    |> page_tabs()
    |> Enum.map(&starter_tab(&1, starter_dashboards()))
  end

  # The tabs that became starters, by their page, and their template.
  @starter_tabs %{
    "/portfolio" => "holdings",
    "/portfolio?tab=allocation" => "allocation_targets",
    "/snapshots" => "snapshots",
    "/risk" => "risk",
    # Sprint 42 T3 and P2 (ADR-0062's amendment of 2026-12-13, point 2).
    "/tax" => "taxes",
    "/predictions" => "predictions"
  }

  defp starter_tab(%{href: href} = tab, dashboards) do
    with {:ok, key} <- Map.fetch(@starter_tabs, href),
         {:ok, id} <- Map.fetch(dashboards, key) do
      %{tab | href: "/dashboards/#{id}"}
    else
      :error -> tab
    end
  end

  # The stored dashboards copied from a starter, the first of each in the
  # menu's order, from the entries this process read once
  # (`PortfolixirWeb.LiveMenu`), so a render reads nothing; none while
  # the ledger holds no booking, which the process reads once, and only
  # where a starter is stored.
  defp starter_dashboards do
    stored =
      for %{type: :dashboard, dashboard: %{template_key: key, id: id}} <-
            Enum.reverse(LiveMenu.entries()),
          is_binary(key),
          into: %{},
          do: {key, id}

    if stored != %{} and LiveMenu.ledger_booked?(), do: stored, else: %{}
  end

  defp page_tabs(current) do
    [
      %{
        label: gettext("Holdings"),
        href: "/portfolio",
        current: current == :holdings,
        icon: :chart_line
      },
      %{
        label: gettext("Allocation & targets"),
        href: "/portfolio?tab=allocation",
        current: current == :allocation,
        icon: :pie
      },
      %{
        label: gettext("Cash flow"),
        href: "/cashflow",
        current: current == :income,
        icon: :chart_bar
      },
      %{
        label: gettext("Snapshots"),
        href: "/snapshots",
        current: current == :snapshots,
        icon: :camera
      },
      %{label: gettext("Tax"), href: "/tax", current: current == :tax, icon: :calc},
      # Sprint 14 D-2 / E1-A: the concentration lens and the portfolio metrics
      # (ADR-0047 §9). The row was built to overflow since #790, so a sixth
      # tab is a list entry, not a layout change.
      %{label: gettext("Risk"), href: "/risk", current: current == :risk, icon: :shield},
      # --- Sprint 26 V2 begin ---
      # Board ux-design-2026-11-06-sprint26-f1, pick A: the calibration
      # report as the seventh tab. It does not depend on the view, which its
      # subtitle says (ADR-0055 §4).
      %{
        label: gettext("Predictions"),
        href: "/predictions",
        current: current == :predictions,
        icon: :target
      }
      # --- Sprint 26 V2 end ---
    ]
  end

  @doc "The Transactions area's tabs (ADR-0022); `current` marks the active one."
  def transactions_tabs(current) do
    [
      %{
        label: gettext("History"),
        href: "/transactions",
        current: current == :history,
        icon: :bars
      },
      %{label: gettext("Import"), href: "/imports", current: current == :import, icon: :upload}
    ]
  end

  # The menu's three groups (ADR-0022's amendment of 2026-11-21, idea board
  # I56 02 A, planning board 01 ①; Sprint 31 D7), which replaced the five
  # task-oriented areas:
  #
  # - **Dashboards**: the stored dashboards in their order, or, with none
  #   stored, the template „Überblick“ marked „Vorlage“ (it opens `/`);
  #   then „Neues Dashboard“.
  # - **Entdecken**: Wealth (until its pass turns its tabs into widgets,
  #   point 1), Securities, News and „Alle Widgets“.
  # - **Pflege**, quiet at the foot: Transactions (with its Import tab),
  #   Accounts & depots, Views, Classifications and the Audit journal.
  #
  # Income is a Wealth tab and Import a Transactions tab, so neither is a
  # menu entry; the menu promises only what exists. Every old route still
  # answers (menu_test.exs).
  defp nav_groups(entries) do
    [
      %{
        key: "dashboards",
        title: gettext("Dashboards"),
        items: Enum.map(entries, &dashboard_item/1) ++ [new_dashboard_item()]
      },
      %{
        key: "discover",
        title: gettext("Discover"),
        items: [
          %{
            id: "nav-portfolio",
            href: "/portfolio",
            label: gettext("Wealth"),
            section: :portfolio,
            icon: :chart_line
          },
          %{
            id: "nav-securities",
            href: "/securities",
            label: gettext("Securities"),
            section: :securities,
            icon: :layers
          },
          # ADR-0056 §10 (board ux-design-2026-11-08-sprint28/01 A): the
          # news page after Securities, its own glyph.
          %{
            id: "nav-news",
            href: "/news",
            label: gettext("News"),
            section: :news,
            icon: :newspaper
          },
          # ADR-0062 §1: the catalogue as a page.
          %{
            id: "nav-widgets",
            href: "/widgets",
            label: gettext("All widgets"),
            section: :widgets,
            icon: :columns
          }
        ]
      },
      %{
        key: "maintenance",
        title: gettext("Maintenance"),
        quiet: true,
        items: [
          %{
            id: "nav-transactions",
            href: "/transactions",
            label: gettext("Transactions"),
            section: :transactions,
            icon: :bars
          },
          %{
            id: "nav-portfolios",
            href: "/portfolios",
            label: gettext("Accounts & depots"),
            section: :portfolios,
            icon: :briefcase
          },
          %{
            # ADR-0024 modification 6: the entry is about views (the task of
            # scoping analytics); buckets are attributes managed from account
            # chips and on the views page, never a sidebar destination.
            id: "nav-buckets",
            href: "/buckets",
            label: gettext("Views"),
            section: :buckets,
            icon: :filter
          },
          %{
            id: "nav-classifications",
            href: "/classifications",
            label: gettext("Classifications"),
            section: :classifications,
            icon: :tag
          },
          %{
            # Sprint 23 V3 (U2; board 03, pick Q6): the journal of every
            # stored change, of every kind, not only bookings.
            id: "nav-journal",
            href: "/journal",
            label: gettext("Audit journal"),
            section: :journal,
            icon: :clock
          }
        ]
      }
    ]
  end

  # A template while none is stored opens `/`, keeps the id the menu's
  # first entry always had, and is marked „Vorlage“; a stored dashboard
  # opens its own address under its name.
  defp dashboard_item(%{type: :template, template: template}),
    do: %{
      id: "nav-dashboard",
      href: "/",
      label: Templates.title(template.key),
      badge: gettext("Template"),
      section: :dashboard,
      icon: :dashboard
    }

  defp dashboard_item(%{type: :dashboard, dashboard: dashboard}),
    do: %{
      id: "nav-dashboard-#{dashboard.id}",
      href: "/dashboards/#{dashboard.id}",
      # An unrenamed starter in the page's language (the S32 closing act).
      label: Portfolixir.Dashboards.display_name(dashboard),
      stored: true,
      section: :dashboard,
      icon: :dashboard
    }

  defp new_dashboard_item,
    do: %{
      id: "nav-new-dashboard",
      href: "/dashboards/new",
      label: gettext("New dashboard"),
      section: :dashboard,
      icon: :plus
    }

  # A dashboard entry is current on its own address: the dashboard page
  # names the one it shows (its path, `/` for the template), so `/` with
  # stored dashboards marks the first.
  defp nav_current?(path, %{section: :dashboard, href: href}), do: path == href

  # Wealth covers its Cash-flow, Snapshots and Tax tabs; Transactions covers
  # its Import tab (ADR-0022). Issue 639: /snapshots was missing, so that
  # surface rendered no current sidebar entry at all. #672 added /cashflow;
  # /income stays claimed because it is a live route that redirects, and a
  # surface must never render without a current sidebar entry.
  defp nav_current?(path, %{section: :portfolio}),
    do:
      path == "/portfolio" or String.starts_with?(path, "/portfolio?") or
        String.starts_with?(path, "/cashflow") or String.starts_with?(path, "/income") or
        String.starts_with?(path, "/tax") or String.starts_with?(path, "/snapshots") or
        String.starts_with?(path, "/risk") or String.starts_with?(path, "/predictions")

  defp nav_current?(path, %{section: :securities}), do: String.starts_with?(path, "/securities")

  defp nav_current?(path, %{section: :news}),
    do: path == "/news" or String.starts_with?(path, "/news?")

  defp nav_current?(path, %{section: :widgets}), do: path == "/widgets"

  defp nav_current?(path, %{section: :portfolios}), do: String.starts_with?(path, "/portfolios")

  defp nav_current?(path, %{section: :transactions}),
    do: String.starts_with?(path, "/transactions") or String.starts_with?(path, "/imports")

  defp nav_current?(path, %{section: :buckets}),
    do: String.starts_with?(path, "/buckets")

  defp nav_current?(path, %{section: :classifications}),
    do: String.starts_with?(path, "/classifications")

  defp nav_current?(path, %{section: :journal}), do: String.starts_with?(path, "/journal")

  defp nav_current?(_path, _item), do: false

  defp theme_modes do
    [
      %{value: "system", label: gettext("System"), icon: :monitor, icon_name: "monitor"},
      %{value: "light", label: gettext("Light"), icon: :sun, icon_name: "sun"},
      %{value: "dark", label: gettext("Dark"), icon: :moon, icon_name: "moon"}
    ]
  end

  defp accent_colors do
    [
      %{value: "violet", label: gettext("Violet")},
      %{value: "teal", label: gettext("Teal")},
      %{value: "coral", label: gettext("Coral")}
    ]
  end

  defp current_locale do
    Gettext.get_locale(PortfolixirWeb.Gettext)
  end

  # The mode of the process that renders the shell (`PortfolixirWeb.PrivacyMode`):
  # set for the request and the LiveView before anything renders.
  defp privacy_on?, do: PortfolixirWeb.PrivacyMode.on?()

  # The language switch links to the page's own address with `locale` set,
  # as the privacy switch does (`PortfolixirWeb.PageAddress`): a tab, the
  # filters and a comparison stay; a preference another site's link put
  # into the address does not (S7E-2); a doubled slash stays local (H26).
  defp locale_href(page_address, current_path, locale),
    do: PageAddress.link(page_address, current_path, ["locale=" <> to_string(locale)])

  defp locale_label("de"), do: gettext("German")
  defp locale_label("en"), do: gettext("English")

  # Compact inline-SVG icon set (subset of the design bundle).
  defp nav_icon(name) do
    {:safe,
     ~s(<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">) <>
       icon_paths(name) <> ~s(</svg>)}
  end

  @doc """
  The inline busy/result slot for operator-triggered actions
  ({components.inline-result}, issue #566): in-flow feedback rendered near the
  triggering controls, replacing the floating auto-dismiss toast.

  `result` is `nil`, `{:busy, message}` while an action runs, or
  `{severity, message}` with a `data_note/1` severity (`:note`, `:attention`,
  `:problem`). Both live regions exist in the DOM before any action so the
  announcement is never lost: `role="status"` carries busy, note and attention;
  `role="alert"` carries a problem answering the action just taken.

  A result persists until the next action, a navigation, or the explicit
  dismiss control — never a timer. The dismiss button sends
  `phx-click="dismiss_result"` (or `dismiss_event`, for a page with more than
  one result slot) to the parent LiveView, which clears the result assign.
  The message is text or safe markup; an optional `follow_up` slot renders a
  remedy inside a note or attention result, before the dismiss control (the
  data note's rule: the remedy is a child of the note).

  `focusable` gives the slot `tabindex="-1"`: never in the tab order, but a
  target the page can move the focus to when the control that triggered the
  action left the page with it (#920, a row action on a security gone
  meanwhile) — so the focus lands on the answer, never on `<body>`
  (WCAG 2.4.3).

  `class` adds a class to the slot: `inline-result--page` marks a page's
  result slot (#1064, pick J7 = A), which keeps the footprint of the alert
  it replaced — none at rest, so a page looks as it did until an action
  answers.

  `focus_return` and `focus_fallback` say where the dismiss gives the focus
  back (#1166, Sprint 21 board 08, pick N13 = A): the server removes the note
  and the focused × with it, so the focus fell to `<body>`. The
  `InlineResult` hook moves it on the ×'s click to the first on the page and
  visible of: `focus_return` (a selector for the trigger, when the page names
  it), the control that had the focus when the result arrived (or the one
  last activated, when the focus sat on the slot or on `<body>`; a control
  activated while a result is on show is the trigger at once, since an answer
  with the same text patches nothing); else
  `focus_fallback`, the section's heading (`tabindex="-1"`,
  `.result-focus-fallback`) or, on a page without one, the toolbar's first
  control. Only the dismiss moves the focus. Both are CSS selectors, as the
  dialogs' `data-focus-return` / `data-focus-fallback` are.
  """
  attr(:id, :string, required: true)
  attr(:result, :any, default: nil)
  attr(:dismiss_event, :string, default: "dismiss_result")
  attr(:focusable, :boolean, default: false)
  attr(:class, :string, default: nil)
  attr(:focus_return, :string, default: nil)
  attr(:focus_fallback, :string, default: nil)
  slot(:follow_up)

  def inline_result(assigns) do
    ~H"""
    <div
      id={@id}
      class={["inline-result", @class]}
      data-role="action-result"
      tabindex={@focusable && "-1"}
      phx-hook="InlineResult"
      data-focus-return={@focus_return}
      data-focus-fallback={@focus_fallback}
    >
      <div id={"#{@id}-status"} role="status" class="inline-result__region">
        <%= case @result do %>
          <% {:busy, message} -> %>
            <span class="inline-result__busy">
              <span class="spinner" aria-hidden="true"></span>
              <%= message %>
            </span>
          <% {severity, message} when severity in [:note, :attention] -> %>
            <.inline_result_note severity={severity} message={message} dismiss_event={@dismiss_event}>
              <%= render_slot(@follow_up) %>
            </.inline_result_note>
          <% _ -> %>
        <% end %>
      </div>
      <div id={"#{@id}-alert"} role="alert" class="inline-result__region">
        <%= case @result do %>
          <% {:problem, message} -> %>
            <.inline_result_note severity={:problem} message={message} dismiss_event={@dismiss_event} />
          <% _ -> %>
        <% end %>
      </div>
    </div>
    """
  end

  attr(:severity, :atom, required: true)
  attr(:message, :any, required: true)
  attr(:dismiss_event, :string, default: "dismiss_result")
  slot(:inner_block)

  defp inline_result_note(assigns) do
    ~H"""
    <.data_note severity={@severity}>
      <%= @message %>
      <%= render_slot(@inner_block) %>
      <button
        type="button"
        class="inline-result__dismiss"
        data-role="result-dismiss"
        phx-click={@dismiss_event}
        aria-label={gettext("Dismiss")}
        title={gettext("Dismiss")}
      >
        &times;
      </button>
    </.data_note>
    """
  end

  @doc """
  The section's ⓘ (I1, #1351; board `ux-design-2026-11-01-sprint22/01-i1`
  ①): a section's method sentences — how a figure is computed, what a term
  means, what a control does — leave the page and sit in one ⓘ beside the
  section's heading, one sentence per `:line`. The basis clauses stay on
  the page as the basis line (UX-DR11). The caller wraps the heading and
  this ⓘ in `div.section-title`, which keeps the heading a pure heading (a
  `<details>` is not phrasing content).

  It is the house `details.metric-tooltip`, so it is placed inside the
  viewport and closed by Escape like every ⓘ (#1336, #1342); its panel is
  wider than a term's (`.metric-tooltip--section`).
  """
  attr(:label, :string, default: nil)
  slot(:line, required: true)

  def section_info(assigns) do
    assigns =
      assign_new(assigns, :aria_label, fn -> assigns.label || gettext("About this section") end)

    ~H"""
    <details class="metric-tooltip metric-tooltip--inline metric-tooltip--section" data-role="section-info">
      <summary aria-label={@aria_label}>ⓘ</summary>
      <p role="tooltip"><%= for {line, index} <- Enum.with_index(@line) do %><br :if={index > 0} /><%= render_slot(line) %><% end %></p>
    </details>
    """
  end

  @doc """
  A data note (UX-DR17): one component, three severities — `:note`,
  `:attention`, `:problem` — each carried by colour AND glyph AND word,
  never colour alone (UX-DR7).

  - The severity word is real DOM text; the glyph is `aria-hidden`.
  - The note itself carries **no** live-region role: politeness is per
    region, never per note. A section that can render several notes wraps
    the list in ONE `role="status"` region; `role="alert"` is reserved for
    a problem note answering an action the operator just took (the
    inline-result case).
  - The remedy control belongs inside the note (a child of `inner_block`,
    or of `:actions` for a clamped note), so it is adjacent in reading
    order, not only in pixels.

  **The clamp** (I1, #1351; board `ux-design-2026-11-01-sprint22/01-i1` ③,
  pick Q1): with `clamp` the note's text (`inner_block`) sits in
  `.data-note__text`, clamped to two lines (three under 560 px), and its
  remedy controls (`:actions`) in `.data-note__actions` below it, never
  under the clamp. The `NoteClamp` hook shows the „mehr“ button only where
  the text is cut, writes its label from `data-more` / `data-less` (the
  server renders it hidden and empty, so a note's text reads the same to a
  test and to a client without the hook) and expands the note on its
  click, so a clamped note needs its `id`. A note that names rows left out of a total keeps every
  count in its first line, so every count stays visible (UX-DR25): with two or more groups the
  caller leads with all their counts.
  """
  attr(:severity, :atom, values: [:note, :attention, :problem], required: true)
  attr(:id, :string, default: nil)
  attr(:clamp, :boolean, default: false)
  attr(:rest, :global)
  slot(:inner_block, required: true)
  slot(:actions)

  def data_note(%{clamp: true, id: nil}) do
    raise ArgumentError, "a clamped data note needs an id for its NoteClamp hook"
  end

  def data_note(assigns) do
    ~H"""
    <div
      id={@id}
      class={["data-note", "data-note--#{@severity}", @clamp && "data-note--clamped"]}
      phx-hook={@clamp && "NoteClamp"}
      {@rest}
    >
      <span class="data-note__icon" aria-hidden="true">
        <.icon name={severity_glyph(@severity)} size={14} />
      </span>
      <span class="data-note__word"><%= severity_word(@severity) %></span>
      <%= if @clamp do %>
        <div class="data-note__body">
          <div id={"#{@id}-text"} class="data-note__text"><%= render_slot(@inner_block) %></div>
          <div :if={@actions != []} class="data-note__actions"><%= render_slot(@actions) %></div>
        </div>
        <button
          type="button"
          class="link-button data-note__more"
          aria-expanded="false"
          aria-controls={"#{@id}-text"}
          data-more={pgettext("data-note clamp", "more")}
          data-less={pgettext("data-note clamp", "less")}
          hidden
        ></button>
      <% else %>
        <div class="data-note__body"><%= render_slot(@inner_block) %><%= render_slot(@actions) %></div>
      <% end %>
    </div>
    """
  end

  @doc """
  Folded data notes (I1, #1351; board `ux-design-2026-11-01-sprint22/01-i1`
  ④): two or more attention or note items in one block fold into one line
  with their counts — „⚠ 1 Achtung · ✳ 1 Hinweis — Details anzeigen“ — at
  the highest folded severity; one item renders on its own. The caller
  passes only the notes that may fold, and their counts: a problem never
  folds and leads its block (⑤), and a note that names rows left out of a
  total never folds, it only clamps (pick Q1, correction 1; UX-DR25). The
  `DisclosureState` hook keeps an opened fold open across patches.
  """
  attr(:id, :string, required: true)
  attr(:attention, :integer, default: 0)
  attr(:note, :integer, default: 0)
  slot(:inner_block, required: true)

  def data_note_fold(assigns) do
    ~H"""
    <%= if @attention + @note >= 2 do %>
      <details
        id={@id}
        class={["data-note-group", "data-note-group--#{if @attention > 0, do: "attention", else: "note"}"]}
        data-role="folded-notes"
        phx-hook="DisclosureState"
      >
        <summary>
          <span :if={@attention > 0} class="data-note-group__count data-note-group__count--attention">
            <span aria-hidden="true"><.icon name={severity_glyph(:attention)} size={14} /></span>
            <%= pngettext("data-note fold", "%{count} Attention", "%{count} Attention", @attention) %>
          </span>
          <span :if={@attention > 0 and @note > 0} aria-hidden="true">·</span>
          <span :if={@note > 0} class="data-note-group__count data-note-group__count--note">
            <span aria-hidden="true"><.icon name={severity_glyph(:note)} size={14} /></span>
            <%= pngettext("data-note fold", "%{count} Note", "%{count} Notes", @note) %>
          </span>
          <%!-- An open fold reads "— Hide details": the stylesheet swaps the
               label on `[open]` from `data-hide`, so no script is needed
               (closing act). --%>
          <span class="data-note-group__toggle" data-hide={gettext("Hide details")}>— <span class="data-note-group__show"><%= gettext("Show details") %></span></span>
        </summary>
        <div class="data-note-group__body"><%= render_slot(@inner_block) %></div>
      </details>
    <% else %>
      <%= render_slot(@inner_block) %>
    <% end %>
    """
  end

  @doc """
  The note for stored text that carries characters the operator cannot see
  (E25 S7, G20; the owner's pick G12.2 = B on board 12-e25-new-marks).

  Every writer refuses such characters now (`Portfolixir.Input.Text`), so
  the note only ever marks a row stored before the rule. It is ONE
  `attention` data note, whatever the count, placed where the stored text
  renders: the sentence ("The text contains 2 invisible characters." or, for
  `subject: :name`, "The name contains …"; for `subject: :former_name`, an
  account's former names, "A former name contains …" — #966, pick H8.5 = A),
  the caller's remedy as a child
  (`inner_block`: a sentence and the control), and the text in a disclosure
  with every such character spelled `[U+XXXX]` — the spelling the MCP
  companion gives the agent. `texts` are the stored texts the note is about
  (`nil` ones are skipped); nothing renders when none carries any.
  """
  attr(:id, :string, default: nil)
  attr(:texts, :list, required: true)
  attr(:subject, :atom, values: [:text, :name, :former_name], default: :text)
  slot(:inner_block)

  def invisible_text_note(assigns) do
    marked = Enum.filter(assigns.texts, &(Text.invisible_count(&1) > 0))

    assigns =
      assigns
      |> assign(:marked, marked)
      |> assign(:count, marked |> Enum.map(&Text.invisible_count/1) |> Enum.sum())

    ~H"""
    <.data_note :if={@count > 0} severity={:attention} id={@id} data-role="invisible-text-note">
      <%= invisible_sentence(@subject, @count, length(@marked)) %>
      <%= render_slot(@inner_block) %>
      <details class="perf-table-disclosure">
        <summary class="disclosure-summary">
          <.icon name={:chevron_right} size={12} class="disclosure-chevron" />
          <%= invisible_summary(@subject) %>
        </summary>
        <p :for={text <- @marked} class="mono"><%= Text.escape_invisible(text) %></p>
      </details>
    </.data_note>
    """
  end

  defp invisible_sentence(:text, count, _marked),
    do:
      ngettext(
        "The text contains %{count} invisible character.",
        "The text contains %{count} invisible characters.",
        count
      )

  defp invisible_sentence(:name, count, _marked),
    do:
      ngettext(
        "The name contains %{count} invisible character.",
        "The name contains %{count} invisible characters.",
        count
      )

  defp invisible_sentence(:former_name, count, 1),
    do:
      ngettext(
        "A former name contains %{count} invisible character.",
        "A former name contains %{count} invisible characters.",
        count
      )

  defp invisible_sentence(:former_name, count, _marked),
    do:
      ngettext(
        "Former names contain %{count} invisible character.",
        "Former names contain %{count} invisible characters.",
        count
      )

  defp invisible_summary(:text), do: gettext("Text with the characters made visible")
  defp invisible_summary(:name), do: gettext("Name with the characters made visible")
  defp invisible_summary(:former_name), do: gettext("Names with the characters made visible")

  @doc """
  The row menu's shell (Part 4 rule 11 of the 2026-09-12 review): a row's
  actions — a destructive one above all — live behind its kebab, never as
  standing buttons on every row. The same popover-or-bottom-sheet markup the
  securities list introduced (`.row-context-menu`, positioned on its trigger
  by the PositionedMenu hook; a bottom sheet under 720 px by CSS), with the
  items as the caller's `row-context-menu__item` buttons. Click-away and
  Escape send `close_row_menu` to the owning LiveView.
  """
  attr(:id, :string, required: true)
  attr(:trigger, :string, required: true, doc: "the DOM id of the kebab that opened it")
  attr(:label, :string, required: true)

  attr(:caption_name, :string,
    default: nil,
    doc:
      "the row's name, shown as the sheet's head under 720 px only, where the menu no " <>
        "longer hangs at its row (board 01, rule 3)"
  )

  attr(:caption_kind, :string,
    default: nil,
    doc: "what the row is, after its name in the caption"
  )

  slot(:inner_block, required: true)

  def row_menu(assigns) do
    ~H"""
    <div
      class="row-context-menu"
      role="menu"
      aria-label={@label}
      phx-click-away="close_row_menu"
      phx-window-keydown="close_row_menu"
      phx-key="Escape"
      id={@id}
      phx-hook="PositionedMenu"
      data-trigger={@trigger}
    >
      <%!-- The kind keeps its separator: glued to the name's last word by a
           no-break space and unwrapped, so no line starts with "·" or holds
           the kind alone (U1, #912, the closing act R10g). --%>
      <div :if={@caption_name} class="row-context-menu__caption" aria-hidden="true">
        <b><%= @caption_name %></b><span :if={@caption_kind} class="row-context-menu__kind"><%= "\u00a0· " <> @caption_kind %></span>
      </div>
      <%= render_slot(@inner_block) %>
    </div>
    """
  end

  @doc """
  A row's kebab — the one trigger every row menu opens from (issue 870).

  Its accessible name says which row it acts on — "Actions for Nordic Timber
  Holdings AB" — so a screen reader tabbing a list, or listing the page's
  buttons, can tell the kebabs apart (WCAG 2.4.6, 4.1.2). `row` is the row's
  name as the reader hears it; `row_name/1` composes one from several parts
  (a transaction's kind, subject and date). The picture is unchanged: the
  name is `aria-label` only. The caller passes the event bindings
  (`phx-click`, `phx-value-*`) through; the kebab's DOM id is what the row
  menu's `trigger` names.
  """
  attr(:id, :string, required: true)
  attr(:row, :string, required: true, doc: "the row's name, as the reader hears it")
  attr(:open, :boolean, required: true, doc: "whether this row's menu is open")
  attr(:rest, :global)

  def row_kebab(assigns) do
    ~H"""
    <button
      type="button"
      id={@id}
      class="row-actions__kebab"
      aria-label={gettext("Actions for %{row}", row: @row)}
      aria-haspopup="menu"
      aria-expanded={to_string(@open)}
      {@rest}
    >
      <.icon name={:ellipsis_vertical} />
    </button>
    """
  end

  @doc """
  A row's name from its parts, for `row_kebab/1`: the parts that are there,
  joined by commas ("Buy, Nordic Timber Holdings AB, 2026-09-01").
  """
  @spec row_name([String.t() | nil]) :: String.t()
  def row_name(parts) do
    parts
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join(", ")
  end

  @doc """
  The freshness marker of a price read (issue 789): attention tone, the
  triangle glyph `aria-hidden`, the word and the quote date as real text, so
  a linear read hears "stale · 2026-08-08" where the eye sees the tone. It
  sits on the line under the price in a value cell; the caller decides
  whether the row is stale (`Catalog.DataQuality.stale_quote?/2`).
  """
  attr(:date, Date, required: true)

  def quote_stale(assigns) do
    ~H"""
    <span class="quote-stale" data-role="quote-stale">
      <.icon name={:alert_triangle} size={12} class="quote-stale__icon" />
      <span><%= pgettext("price freshness", "stale") %> · <%= PortfolixirWeb.Format.date(@date) %></span>
    </span>
    """
  end

  defp severity_glyph(:note), do: :asterisk
  defp severity_glyph(:attention), do: :alert_triangle
  defp severity_glyph(:problem), do: :alert_octagon

  # The severity vocabulary of UX-DR17, verbatim — spec, code and UI share it.
  # pgettext: "Note" is also the securities note-field label ("Notiz"); the
  # severity word translates differently ("Hinweis"), so it needs its own
  # message context.
  defp severity_word(:note), do: pgettext("data-note severity", "Note")
  defp severity_word(:attention), do: pgettext("data-note severity", "Attention")
  defp severity_word(:problem), do: pgettext("data-note severity", "Problem")

  @doc "Renders one of the named inline SVG icons at the given size."
  attr(:name, :atom, required: true)
  attr(:size, :integer, default: 16)
  attr(:class, :string, default: nil)
  attr(:rest, :global)

  # raw/1 renders path literals fixed at compile time, chosen by the icon's
  # atom name: every icon_paths/1 clause, the catch-all for an unknown name
  # included, returns a literal with no interpolation, so no value from a
  # request or the database reaches it (sobelow 0.16, #1006).
  # sobelow_skip ["XSS.Raw"]
  def icon(assigns) do
    ~H"""
    <svg
      width={@size}
      height={@size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.6"
      stroke-linecap="round"
      stroke-linejoin="round"
      class={@class}
      aria-hidden="true"
      {@rest}
    ><%= Phoenix.HTML.raw(icon_paths(@name)) %></svg>
    """
  end

  defp icon_paths(:dashboard),
    do:
      ~s(<rect x="3" y="3" width="8" height="8" rx="1.5"/><rect x="13" y="3" width="8" height="5" rx="1.5"/><rect x="13" y="10" width="8" height="11" rx="1.5"/><rect x="3" y="13" width="8" height="8" rx="1.5"/>)

  defp icon_paths(:layers),
    do: ~s(<path d="m12 2 10 6-10 6L2 8Z"/><path d="m2 16 10 6 10-6"/><path d="m2 12 10 6 10-6"/>)

  # --- S28 N7 begin ---
  # The news page (sidebar and its Reports tab): a folded paper with lines.
  defp icon_paths(:newspaper),
    do:
      ~s(<path d="M4 5h13v14a1 1 0 0 0 1 1H6a2 2 0 0 1-2-2Z"/><path d="M17 9h3v10a1 1 0 0 1-2 0"/><path d="M7 9h7M7 13h7M7 16h4"/>)

  # Its Feeds tab: a source sending in waves.
  defp icon_paths(:signal),
    do: ~s(<circle cx="6" cy="18" r="1.5"/><path d="M5 11a8 8 0 0 1 8 8M5 5a14 14 0 0 1 14 14"/>)

  # --- S28 N7 end ---
  defp icon_paths(:bookmark), do: ~s(<path d="M19 21V5a2 2 0 0 0-2-2H7a2 2 0 0 0-2 2v16l7-4Z"/>)

  defp icon_paths(:briefcase),
    do:
      ~s(<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/>)

  defp icon_paths(:folder),
    do: ~s(<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/>)

  defp icon_paths(:calc),
    do:
      ~s(<rect x="5" y="3" width="14" height="18" rx="2"/><path d="M9 7h6"/><circle cx="9" cy="11" r=".6"/><circle cx="12" cy="11" r=".6"/><circle cx="15" cy="11" r=".6"/><circle cx="9" cy="14" r=".6"/><circle cx="12" cy="14" r=".6"/><circle cx="15" cy="14" r=".6"/><path d="M9 17h6"/>)

  defp icon_paths(:bars), do: ~s(<path d="M4 4h16M4 12h16M4 20h16"/>)

  defp icon_paths(:pie),
    do: ~s(<path d="M21 12A9 9 0 1 1 12 3v9Z"/><path d="M21 12a9 9 0 0 0-9-9v9h9Z"/>)

  defp icon_paths(:shield),
    do: ~s(<path d="M12 21s7-3.5 7-9V5.5L12 3 5 5.5V12c0 5.5 7 9 7 9Z"/>)

  # Sprint 26 V2 (board 02, pick A): the Predictions tab's target, a glyph
  # no other destination carries.
  defp icon_paths(:target),
    do:
      ~s(<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="4.5"/><circle cx="12" cy="12" r=".6"/>)

  defp icon_paths(:chart_line), do: ~s(<path d="M3 17 9 11l4 4 8-8"/>)
  defp icon_paths(:chart_bar), do: ~s(<path d="M3 20V8M9 20V4M15 20v-8M21 20v-5"/>)
  defp icon_paths(:coins), do: ~s(<circle cx="9" cy="9" r="6"/><circle cx="16" cy="16" r="6"/>)

  defp icon_paths(:tag),
    do:
      ~s(<path d="M20.6 11.4 12 2H4v8l9.4 9.4a2 2 0 0 0 2.8 0l4.4-4.4a2 2 0 0 0 0-2.8Z"/><circle cx="7.5" cy="7.5" r="1.2"/>)

  defp icon_paths(:globe),
    do:
      ~s(<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>)

  defp icon_paths(:building),
    do: ~s(<rect x="4" y="2" width="16" height="20" rx="1"/><path d="M10 22v-4h4v4"/>)

  defp icon_paths(:compass), do: ~s(<circle cx="12" cy="12" r="9"/><path d="m16 8-2 6-6 2 2-6Z"/>)

  defp icon_paths(:settings),
    do: ~s(<circle cx="12" cy="12" r="3"/><circle cx="12" cy="12" r="9"/>)

  defp icon_paths(:monitor),
    do: ~s(<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/>)

  defp icon_paths(:sun),
    do:
      ~s(<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/>)

  # The privacy mode's switch (Sprint 26 P1, board 01): an eye, crossed out
  # while the mode is on.
  defp icon_paths(:eye),
    do:
      ~s(<path d="M2 12c1-2.5 5-7 10-7s9 4.5 10 7c-1 2.5-5 7-10 7S3 14.5 2 12Z"/><circle cx="12" cy="12" r="3"/>)

  defp icon_paths(:eye_off),
    do:
      ~s(<path d="M3 3l18 18"/><path d="M10.6 5.1A9.8 9.8 0 0 1 12 5c5 0 9 4.5 10 7-0.4 1-1.3 2.4-2.6 3.7M6.6 6.6C4.4 8 2.8 10.2 2 12c1 2.5 5 7 10 7 1.9 0 3.6-.6 5.1-1.5"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2"/>)

  defp icon_paths(:moon),
    do: ~s(<path d="M20 14.3A7.4 7.4 0 0 1 9.7 4a7.4 7.4 0 1 0 10.3 10.3Z"/>)

  defp icon_paths(:plus), do: ~s(<path d="M12 5v14M5 12h14"/>)

  defp icon_paths(:upload),
    do: ~s(<path d="M12 3v12M7 8l5-5 5 5"/><path d="M5 19h14"/>)

  defp icon_paths(:filter),
    do: ~s(<path d="M3 5h18l-7 9v6l-4-2v-4Z"/>)

  defp icon_paths(:columns),
    do:
      ~s(<rect x="3" y="4" width="6" height="16" rx="1"/><rect x="11" y="4" width="6" height="16" rx="1"/><rect x="19" y="4" width="2" height="16" rx="1"/>)

  defp icon_paths(:search),
    do: ~s(<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>)

  defp icon_paths(:trash),
    do:
      ~s(<path d="M4 7h16"/><path d="M9 7V4h6v3"/><path d="M6 7v13a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2V7"/><path d="M10 11v7M14 11v7"/>)

  defp icon_paths(:x), do: ~s(<path d="M6 6l12 12M18 6 6 18"/>)

  defp icon_paths(:chevron_right), do: ~s(<path d="m9 6 6 6-6 6"/>)

  defp icon_paths(:refresh_cw),
    do: ~s(<path d="M21 12a9 9 0 1 1-3.2-6.9"/><path d="M21 4v5h-5"/>)

  defp icon_paths(:ellipsis),
    do:
      ~s(<circle cx="5" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="19" cy="12" r="1.2"/>)

  defp icon_paths(:ellipsis_vertical),
    do:
      ~s(<circle cx="12" cy="6" r="1.4"/><circle cx="12" cy="12" r="1.4"/><circle cx="12" cy="18" r="1.4"/>)

  defp icon_paths(:copy),
    do: ~s(<rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>)

  defp icon_paths(:edit), do: ~s(<path d="M4 20h4l10-10-4-4L4 16Z"/>)

  # Merge (ADR-0050, board 01): two lines joining into one arrow — an
  # addition, because no existing glyph carries the meaning and a second
  # meaning for one is banned (UX-DR16).
  defp icon_paths(:merge),
    do: ~s(<path d="M4 6h4.5l5.5 6h6"/><path d="M4 18h4.5l5.5-6"/><path d="m17 9 3 3-3 3"/>)

  defp icon_paths(:archive),
    do: ~s(<rect x="3" y="4" width="18" height="4"/><path d="M5 8v12h14V8M10 12h4"/>)

  defp icon_paths(:external_link),
    do:
      ~s(<path d="M14 4h6v6M10 14 20 4M19 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1h5"/>)

  defp icon_paths(:maximize),
    do: ~s(<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>)

  defp icon_paths(:minimize),
    do: ~s(<path d="M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"/>)

  defp icon_paths(:image),
    do:
      ~s(<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><path d="m21 15-5-5L5 21"/>)

  # Snapshots tab (issue 668): a snapshot is a frozen picture of a depot, so
  # the glyph is a camera — an addition, because no existing glyph carries
  # that meaning and reusing one would create a second meaning (UX-DR16).
  defp icon_paths(:camera),
    do:
      ~s(<path d="M23 19a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4l2-3h6l2 3h4a2 2 0 0 1 2 2Z"/><circle cx="12" cy="13" r="4"/>)

  # The three severity glyphs (UX-DR17, decided 2026-08-05): additions to the
  # set — no existing glyph carries a severity reading, and a second meaning
  # for an existing glyph is banned (UX-DR16).
  # Note: the typographic footnote mark — three strokes crossing at 12,12.
  defp icon_paths(:asterisk),
    do: ~s(<path d="M12 5v14M5.94 8.5l12.12 7M18.06 8.5l-12.12 7"/>)

  # Attention: rounded triangle, apex up, centred stroke and dot below.
  defp icon_paths(:alert_triangle),
    do:
      ~s(<path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0Z"/><path d="M12 9v4"/><circle cx="12" cy="17" r=".6"/>)

  # Problem: regular octagon, flat side up, same interior stroke-and-dot.
  defp icon_paths(:alert_octagon),
    do:
      ~s(<path d="M7.86 2h8.28L22 7.86v8.28L16.14 22H7.86L2 16.14V7.86L7.86 2Z"/><path d="M12 8v4"/><circle cx="12" cy="16" r=".6"/>)

  # Freshness (State Patterns → Stale data, issue 789): a circle with hour
  # and minute strokes, the house 24×24 idiom.
  defp icon_paths(:clock), do: ~s(<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>)

  defp icon_paths(:logout),
    do:
      ~s(<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5"/><path d="M21 12H9"/>)

  # A pinned period (Sprint 41 K1; ADR-0062's amendment of 2026-12-13, the
  # addition of 2026-12-15): a push pin, its head and its needle, in place
  # of the pin emoji the widget's period mark drew; the house 24×24 idiom.
  defp icon_paths(:pin),
    do: ~s(<path d="M9 3h6"/><path d="M10 3v6l-3 4h10l-3-4V3"/><path d="M12 13v8"/>)

  defp icon_paths(_), do: ~s(<circle cx="12" cy="12" r="5"/>)
end
