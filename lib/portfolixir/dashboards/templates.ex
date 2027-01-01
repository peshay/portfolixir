defmodule Portfolixir.Dashboards.Templates do
  @moduledoc """
  The curated templates (ADR-0062 §3): layouts defined in code and
  versioned with the release, never stored and never edited. „Anpassen“
  copies one into a stored dashboard (`Portfolixir.Dashboards.copy_template/3`);
  the gallery offers each (Sprint 32 S4), the starters and the themes
  „Performance“, „Krypto Lover“, „Rücksetzer“ and „Einkommen & Steuer“.

  A template names only kinds that exist in its release; a template whose
  kinds are not all built is not offered. A template marked `starter` is
  stored once, on the first start of the release that brings it
  (`Portfolixir.Dashboards.Starters`; ADR-0062's amendment of 2026-11-25,
  point 5); from then on the copy is the operator's. Sprint 31 ships „Überblick“
  (`"overview"`) only, its layout as planning board 01 ① draws it on the
  12-column grid; the other four of board 03 follow with their widgets.
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets

  # „Überblick“ as board 04 of the I63 set draws it (ADR-0062's amendment
  # of 2026-12-03, point 4; Sprint 34 C5): the same eleven widgets as
  # Sprint 32 E4's board 09, three of them a size larger so no cell stays
  # empty: „Gesamtwert“ M with „Datenqualität“ S and „Abseits des Ziels“ S
  # in the first row, as the old Overview's total card beside its strip;
  # „Fällig“ M over „Snapshots“ M beside the sale review. A copy stored
  # earlier keeps the layout it was stored with (no migration; the
  # amendment's point 4); the gallery copies this one.
  @overview %{
    key: "overview",
    title: "Overview",
    # Sprint 32 S3: stored once on the first start of this release
    # (`Portfolixir.Dashboards.Starters`).
    starter: true,
    asks_scope: false,
    layout: [
      %{"kind" => "total_value", "size" => "M", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "data_quality", "size" => "S", "col" => 7, "row" => 1, "settings" => %{}},
      %{"kind" => "off_target", "size" => "S", "col" => 10, "row" => 1, "settings" => %{}},
      %{"kind" => "performance", "size" => "XL", "col" => 1, "row" => 3, "settings" => %{}},
      %{"kind" => "allocation_drift", "size" => "L", "col" => 1, "row" => 7, "settings" => %{}},
      %{"kind" => "movers", "size" => "L", "col" => 7, "row" => 7, "settings" => %{}},
      %{"kind" => "dips", "size" => "L", "col" => 1, "row" => 11, "settings" => %{}},
      %{"kind" => "bitcoin_cycle", "size" => "L", "col" => 7, "row" => 11, "settings" => %{}},
      %{"kind" => "sale_review", "size" => "L", "col" => 1, "row" => 15, "settings" => %{}},
      %{"kind" => "due", "size" => "M", "col" => 7, "row" => 15, "settings" => %{}},
      %{"kind" => "snapshots", "size" => "M", "col" => 7, "row" => 17, "settings" => %{}}
    ]
  }

  # --- S32 W1 begin ---
  # „Bestände“ (I57; board ux-design-2026-11-25-sprint32/02 ①; Sprint 32
  # W1): Wealth's tab „Bestände“ as a starter, its sections as section
  # widgets in the tab's order, each a „Zeile“, one under the other.
  @holdings %{
    key: "holdings",
    title: "Holdings",
    starter: true,
    asks_scope: false,
    layout: [
      %{
        "kind" => "wealth_key_figures",
        "size" => "row",
        "col" => 1,
        "row" => 1,
        "settings" => %{}
      },
      %{"kind" => "data_notes", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}},
      %{"kind" => "performance", "size" => "row", "col" => 1, "row" => 3, "settings" => %{}},
      %{"kind" => "contribution", "size" => "row", "col" => 1, "row" => 4, "settings" => %{}},
      %{"kind" => "positions", "size" => "row", "col" => 1, "row" => 5, "settings" => %{}},
      %{"kind" => "cash_accounts", "size" => "row", "col" => 1, "row" => 6, "settings" => %{}}
    ]
  }
  # --- S32 W1 end ---

  # --- S32 W2 begin ---
  # „Allokation & Ziele“ (I57; board 02 ②; Sprint 32 W2): Wealth's tab as
  # a starter, its two sections as section widgets in the size „Zeile“, in
  # the tab's order — the summary line, then the allocation.
  @allocation_targets %{
    key: "allocation_targets",
    title: "Allocation & targets",
    starter: true,
    asks_scope: false,
    layout: [
      %{"kind" => "summary_line", "size" => "row", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "allocation", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}}
    ]
  }

  # --- S32 W2 end ---

  # --- S32 W3 begin ---
  # „Snapshots“ (I57; board 02 ②; Sprint 32 W3): Wealth's tab as a starter,
  # the comparison over the list, as the tab draws them.
  @snapshots %{
    key: "snapshots",
    title: "Snapshots",
    starter: true,
    asks_scope: false,
    layout: [
      %{
        "kind" => "snapshot_comparison",
        "size" => "row",
        "col" => 1,
        "row" => 1,
        "settings" => %{}
      },
      %{"kind" => "snapshot_list", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}}
    ]
  }

  # --- S32 W3 end ---

  # --- S32 W4 begin ---
  # „Risiko“ (I57; board 02 ②; Sprint 32 W4): Wealth's tab as a starter,
  # its six sections in the tab's order, each in the size „Zeile“.
  @risk %{
    key: "risk",
    title: "Risk",
    starter: true,
    asks_scope: false,
    layout: [
      %{"kind" => "own_rules", "size" => "row", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "key_figures", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}},
      %{"kind" => "crash_section", "size" => "row", "col" => 1, "row" => 3, "settings" => %{}},
      %{"kind" => "top_holdings", "size" => "row", "col" => 1, "row" => 4, "settings" => %{}},
      %{"kind" => "concentration", "size" => "row", "col" => 1, "row" => 5, "settings" => %{}},
      %{
        "kind" => "asset_class_limits",
        "size" => "row",
        "col" => 1,
        "row" => 6,
        "settings" => %{}
      }
    ]
  }

  # --- S32 W4 end ---

  # --- S42 T3 begin ---
  # „Steuern“ (ADR-0062's amendment of 2026-12-13, point 2, and of
  # 2026-12-17, point 5; board ux-design-2026-12-13-sprint41/03 A; Sprint
  # 42 T3): Wealth's tab as a starter, after „Risiko“, its two sections in
  # the tab's order, each in the size „Zeile“ — the tax-free sale
  # headroom, then the recorded statements. The forms stay on the page.
  @taxes %{
    key: "taxes",
    title: "Taxes",
    starter: true,
    asks_scope: false,
    layout: [
      %{"kind" => "tax_budget", "size" => "row", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "tax_statements", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}}
    ]
  }

  # --- S42 T3 end ---

  # --- S42 P2 begin ---
  # „Prognosen“ (ADR-0062's amendment of 2026-12-13, point 2, and of
  # 2026-12-17, points 4 and 5; board ux-design-2026-12-13-sprint41/03;
  # Sprint 42 P2): Wealth's tab as a starter, after „Steuern“, its two
  # sections in the tab's order, each in the size „Zeile“ — the
  # calibration, then every prediction —, each with its own filters.
  @predictions %{
    key: "predictions",
    title: "Predictions",
    starter: true,
    asks_scope: false,
    layout: [
      %{
        "kind" => "prediction_calibration",
        "size" => "row",
        "col" => 1,
        "row" => 1,
        "settings" => %{}
      },
      %{"kind" => "prediction_list", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}}
    ]
  }

  # --- S42 P2 end ---

  # „Cashflow“ (#1611; ADR-0062's second amendment of 2027-01-01, point 1;
  # board ux-design-2027-01-01-sprint45/02): the last of Wealth's tabs as a
  # starter, after the others, so an instance that holds them gets it behind
  # them. What came in, what was paid in and out, what it cost, then the
  # closed trades and what followed a sale, each in the size „Zeile“.
  @cashflow %{
    key: "cashflow",
    title: "Cash flow",
    starter: true,
    asks_scope: false,
    layout: [
      %{"kind" => "income", "size" => "row", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "external_flows", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}},
      %{"kind" => "costs", "size" => "row", "col" => 1, "row" => 3, "settings" => %{}},
      %{"kind" => "realized_gains", "size" => "row", "col" => 1, "row" => 4, "settings" => %{}},
      %{"kind" => "sale_hindsight", "size" => "row", "col" => 1, "row" => 5, "settings" => %{}}
    ]
  }

  # --- S32 S5 begin ---
  # The themes (I61; board 03 ①; Sprint 32 S5), offered in the gallery
  # beside the starters, never stored by the boot, in the board's order.
  #
  # „Performance“ and „Einkommen & Steuer“ waited for „Rendite je Monat“,
  # „Handelsaktivität“ and the sections of „Cashflow“ (ADR-0062 §13).
  #
  # „Performance“: four returns at fixed periods over the course, whose period
  # is the dashboard's. None of the four is 1J, the one a dashboard opens
  # with, so no figure stands twice on the first look (the amendment of
  # 2026-12-31, point 1).
  @performance %{
    key: "performance",
    title: "Performance",
    starter: false,
    asks_scope: false,
    layout: [
      %{
        "kind" => "performance",
        "size" => "S",
        "col" => 1,
        "row" => 1,
        "settings" => %{"period" => "1m"}
      },
      %{
        "kind" => "performance",
        "size" => "S",
        "col" => 4,
        "row" => 1,
        "settings" => %{"period" => "ytd"}
      },
      %{
        "kind" => "performance",
        "size" => "S",
        "col" => 7,
        "row" => 1,
        "settings" => %{"period" => "3y"}
      },
      %{
        "kind" => "performance",
        "size" => "S",
        "col" => 10,
        "row" => 1,
        "settings" => %{"period" => "max"}
      },
      %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 3, "settings" => %{}},
      %{"kind" => "monthly_returns", "size" => "L", "col" => 7, "row" => 3, "settings" => %{}},
      %{"kind" => "movers", "size" => "L", "col" => 1, "row" => 7, "settings" => %{}},
      %{"kind" => "contribution", "size" => "L", "col" => 7, "row" => 7, "settings" => %{}}
    ]
  }

  # „Einkommen & Steuer“: what came in, what it cost, what may still be sold
  # free of tax, and the trades that cost it, each a „Zeile“. What was paid in
  # and out and the closed trades stay with „Cashflow“.
  @income_tax %{
    key: "income_tax",
    title: "Income & tax",
    starter: false,
    asks_scope: false,
    layout: [
      %{"kind" => "income", "size" => "row", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "costs", "size" => "row", "col" => 1, "row" => 2, "settings" => %{}},
      %{"kind" => "tax_budget", "size" => "row", "col" => 1, "row" => 3, "settings" => %{}},
      %{"kind" => "trading_activity", "size" => "row", "col" => 1, "row" => 4, "settings" => %{}}
    ]
  }

  # „Krypto Lover“ (board 09's simulation): the cycle at XL, then the
  # performance and the tops and flops, the distance to the high and the
  # dips at L; it asks for a scope, the operator's crypto view.
  @krypto_lover %{
    key: "krypto_lover",
    title: "Crypto Lover",
    starter: false,
    asks_scope: true,
    layout: [
      %{"kind" => "bitcoin_cycle", "size" => "XL", "col" => 1, "row" => 1, "settings" => %{}},
      %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 5, "settings" => %{}},
      %{"kind" => "movers", "size" => "L", "col" => 7, "row" => 5, "settings" => %{}},
      %{"kind" => "distance_to_high", "size" => "L", "col" => 1, "row" => 9, "settings" => %{}},
      %{"kind" => "dips", "size" => "L", "col" => 7, "row" => 9, "settings" => %{}}
    ]
  }

  # „Rücksetzer“ as board 11 draws it (D-15; the owner's description of
  # 2026-11-25; the name the owner's silence kept): the crash chart over
  # the year and pinned to 1M as the zoom, the dips compared, the tops and
  # flops pinned to 1W and to 1M, the dips again in „Erholt“ (Sprint 44 W3:
  # both were kinds of their own). The board's tops and flops tiles are
  # 6 × 4, the kind's L (it takes no M).
  @pullbacks %{
    key: "pullbacks",
    title: "Pullbacks",
    starter: false,
    asks_scope: false,
    layout: [
      %{"kind" => "crash_chart", "size" => "XL", "col" => 1, "row" => 1, "settings" => %{}},
      %{
        "kind" => "crash_chart",
        "size" => "L",
        "col" => 1,
        "row" => 5,
        "settings" => %{"period" => "1m"}
      },
      %{"kind" => "dips", "size" => "L", "col" => 7, "row" => 5, "settings" => %{}},
      %{
        "kind" => "movers",
        "size" => "L",
        "col" => 1,
        "row" => 9,
        "settings" => %{"period" => "1w"}
      },
      %{
        "kind" => "movers",
        "size" => "L",
        "col" => 7,
        "row" => 9,
        "settings" => %{"period" => "1m"}
      },
      %{
        "kind" => "dips",
        "size" => "XL",
        "col" => 1,
        "row" => 13,
        "settings" => %{"mode" => "recovery"}
      }
    ]
  }

  # --- S32 S5 end ---

  @templates [
    @overview,
    # --- S32 W1 begin ---
    @holdings,
    # --- S32 W1 end ---
    # --- S32 W2 begin ---
    @allocation_targets,
    # --- S32 W2 end ---
    # --- S32 W3 begin ---
    @snapshots,
    # --- S32 W3 end ---
    # --- S32 W4 begin ---
    @risk,
    # --- S32 W4 end ---
    # --- S42 T3 begin ---
    @taxes,
    # --- S42 T3 end ---
    # --- S42 P2 begin ---
    @predictions,
    # --- S42 P2 end ---
    @cashflow,
    @performance,
    @krypto_lover,
    @pullbacks,
    @income_tax
  ]
  @by_key Map.new(@templates, &{&1.key, &1})

  @type t :: %{
          key: String.t(),
          title: String.t(),
          starter: boolean(),
          asks_scope: boolean(),
          layout: [map()]
        }

  @doc "The templates this release offers, in the menu's order."
  @spec templates() :: [t()]
  def templates, do: @templates

  @doc """
  The templates marked as starters (ADR-0062's amendment of 2026-11-25,
  point 5; Sprint 32 S3), in the menu's order: each is stored once, on the
  first start of the release that brings it. A pass that turns a screen
  into a starter only adds its template here with `starter: true`.
  """
  @spec starters() :: [t()]
  def starters, do: Enum.filter(@templates, & &1.starter)

  @doc """
  Of `templates`, the ones the gallery and the menu may offer (ADR-0062
  §3; the amendment of 2026-11-25, point 5): each whose kinds are all
  registered (`Portfolixir.Dashboards.Widgets`), in the order given. A
  template naming a kind its release does not build is left out.
  """
  @spec offered([t()]) :: [t()]
  def offered(templates) when is_list(templates) do
    Enum.filter(templates, fn template ->
      Enum.all?(template.layout, &match?({:ok, _}, Widgets.fetch(&1["kind"])))
    end)
  end

  @doc """
  The gallery's group of a template (board 03 ①): `"starter"`, a screen of
  today shipped as a starter dashboard, or `"theme"`.
  """
  @spec group(t()) :: String.t()
  def group(%{starter: true}), do: "starter"
  def group(_template), do: "theme"

  @doc "The template under `key`, matched as a string, or `:error`."
  @spec fetch(term()) :: {:ok, t()} | :error
  def fetch(key) when is_binary(key), do: Map.fetch(@by_key, key)
  def fetch(_key), do: :error

  @doc "The template's title in the current locale; `nil` for an unknown key."
  @spec title(term()) :: String.t() | nil
  def title("overview"), do: pgettext("dashboard template", "Overview")
  def title("performance"), do: pgettext("dashboard template", "Performance")
  def title("krypto_lover"), do: pgettext("dashboard template", "Crypto Lover")
  def title("pullbacks"), do: pgettext("dashboard template", "Pullbacks")
  def title("income_tax"), do: pgettext("dashboard template", "Income & tax")
  # --- S32 W1 begin ---
  def title("holdings"), do: pgettext("dashboard template", "Holdings")
  # --- S32 W1 end ---
  # --- S32 W2 begin ---
  def title("allocation_targets"), do: pgettext("dashboard template", "Allocation & targets")
  # --- S32 W2 end ---
  # --- S32 W3 begin ---
  def title("snapshots"), do: pgettext("dashboard template", "Snapshots")
  # --- S32 W3 end ---
  # --- S32 W4 begin ---
  def title("risk"), do: pgettext("dashboard template", "Risk")
  # --- S32 W4 end ---
  # --- S42 T3 begin ---
  def title("taxes"), do: pgettext("dashboard template", "Taxes")
  # --- S42 T3 end ---
  # --- S42 P2 begin ---
  def title("predictions"), do: pgettext("dashboard template", "Predictions")
  # --- S42 P2 end ---
  def title("cashflow"), do: pgettext("dashboard template", "Cash flow")
  def title(_key), do: nil

  @doc """
  The template's line under its title in the gallery (board 03 ①), in the
  current locale; `nil` for an unknown key.
  """
  @spec subtitle(term()) :: String.t() | nil
  def subtitle("overview"), do: pgettext("dashboard template", "as today's start page")
  # --- S32 W1 begin ---
  def subtitle("holdings"),
    do: pgettext("dashboard template", "key figures, performance, positions, cash accounts")

  # --- S32 W1 end ---

  def subtitle("performance"),
    do: pgettext("dashboard template", "the return over every period")

  def subtitle("income_tax"),
    do: pgettext("dashboard template", "what comes in and what goes out")

  def subtitle("krypto_lover"),
    do: pgettext("dashboard template", "cycle, halving, a crypto view")

  def subtitle("pullbacks"),
    do:
      pgettext(
        "dashboard template",
        "the falls and the recoveries compared, short tops and flops"
      )

  # --- S32 W2 begin ---
  def subtitle("allocation_targets"),
    do: pgettext("dashboard template", "the actual weights beside the target plan")

  # --- S32 W2 end ---

  # --- S32 W3 begin ---
  def subtitle("snapshots"),
    do: pgettext("dashboard template", "the comparison with a snapshot, every snapshot")

  # --- S32 W3 end ---

  # --- S32 W4 begin ---
  def subtitle("risk"),
    do: pgettext("dashboard template", "own rules, portfolio metrics, crashes, concentration")

  # --- S32 W4 end ---

  # --- S42 T3 begin ---
  def subtitle("taxes"),
    do: pgettext("dashboard template", "tax-free trim budget, recorded statements")

  # --- S42 T3 end ---

  # --- S42 P2 begin ---
  def subtitle("predictions"),
    do: pgettext("dashboard template", "the calibration, every prediction")

  # --- S42 P2 end ---

  def subtitle("cashflow"),
    do: pgettext("dashboard template", "income, deposits & withdrawals, costs, trades")

  def subtitle(_key), do: nil

  @doc """
  The names of the view a template that asks for a scope suggests (board
  03 ②, where „Krypto Lover“'s dialog shows „Krypto ▾“; the S32 closing
  act): the name in every language the release speaks („Crypto“,
  „Krypto“), since a view's name is the operator's word in whichever
  language they wrote it; the dialog matches them against the stored
  views' names, ignoring case, to preselect the first that matches. `nil`
  for a template that suggests none.
  """
  @spec suggested_scope(term()) :: [String.t()] | nil
  def suggested_scope("krypto_lover"),
    do: in_every_locale(fn -> pgettext("dashboard template scope", "Crypto") end)

  def suggested_scope(_key), do: nil

  defp in_every_locale(fun) do
    PortfolixirWeb.Gettext
    |> Gettext.known_locales()
    |> Enum.map(&Gettext.with_locale(PortfolixirWeb.Gettext, &1, fun))
    |> then(&[fun.() | &1])
    |> Enum.uniq()
  end
end
