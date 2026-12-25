defmodule PortfolixirWeb.ApiV1BandsTest do
  # The stacked chart's bands over the API, in the performance family's three
  # forms (I23, FR-53; the category filter FR-56, the lines FR-57). How a band
  # is computed is `Portfolixir.Portfolios.Performance.BandsTest`'s, with
  # `BandsFilterTest` and `BandsReturnsTest` beside it.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      cash!: 2,
      category!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      tree!: 1,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Api.V1.JSON

  # All in EUR, the year before this one:
  #
  #   01-02  deposit 10000; buy Alpha Fund 10 @ 100 (closes 100, then 130 on
  #          12-31)
  #   03-02  buy Beta Share 5 @ 40 (never quoted: priced by its trade)
  #
  # The tree "Strategy" files Alpha under Growth; Beta is filed nowhere. The
  # view holds the portfolio's two accounts, so the three forms read one scope.
  defp world! do
    year = Clock.today().year - 1
    on = &Date.new!(year, &1, &2)

    world = base_world()
    alpha = create_security!(name: "Alpha Fund", ticker: "ALF")
    beta = create_security!(name: "Beta Share", ticker: "BTS")

    deposit!(world, "10000", on.(1, 2))
    buy!(world, alpha, quantity: "10", price: "100", date: on.(1, 2))
    put_quotes!(alpha, [{on.(1, 2), "100"}, {on.(12, 31), "130"}])
    buy!(world, beta, quantity: "5", price: "40", date: on.(3, 2))

    tree = tree!("Strategy")
    growth = category!(tree, "Growth", color: "#112233")
    assign!(alpha, growth)
    view = view_over!([world.depot], [world.cash])

    query = "/performance/bands?year=#{year}&classification_id=#{tree.id}"

    Map.merge(world, %{
      year: year,
      alpha: alpha,
      beta: beta,
      tree: tree,
      growth: growth,
      view: view,
      of_portfolio: "/api/v1/portfolios/#{world.portfolio.id}" <> query,
      of_view: "/api/v1/views/#{view.id}" <> query,
      of_all: "/api/v1" <> query
    })
  end

  # User story (I23, FR-53; the metric rule of AGENTS.md):
  # As the operator's agent reading what a scope's wealth is made of,
  # I want one read that answers the value series split into bands, and how
  # they were computed,
  # so that I can tell the operator what the stacked chart shows, from the same
  # figures.
  #
  # Acceptance criteria:
  # - The answer names its scope, period, window, level, sort, scale and tree
  #   with how that tree was chosen.
  # - Each band carries its colour, its values (decimal strings aligned with
  #   dates), its flows, its share and its change; the largest is first.
  # - level=total is one band, the performance read's own series.
  # - computation_basis states the input series, the window, that there is no
  #   reference, how the tree is chosen, what merges into other, and what a
  #   day without a price or a changed category does.
  test "answers the value series split into bands, with its computation basis" do
    w = world!()
    data = api_data(w.of_portfolio)
    window = %{"start_date" => "#{w.year}-01-02", "end_date" => "#{w.year}-12-31"}

    assert Map.drop(data, ["dates", "bands", "as_of", "computation_basis"]) ==
             Map.merge(window, %{
               "portfolio_id" => w.portfolio.id,
               "view_id" => nil,
               "period" => "#{w.year}",
               "base_currency" => "EUR",
               "level" => "category",
               "sort" => "size",
               "scale" => "value",
               "parent" => nil,
               "classification" => %{
                 "id" => w.tree.id,
                 "name" => "Strategy",
                 "chosen_by" => "requested"
               },
               "category" => nil,
               "category_id" => nil,
               "stale" => false
             })

    # On the last day: cash 8800, Alpha 10 at 130, Beta 5 at 40.
    assert [cash, growth, unclassified] = data["bands"]
    assert %{"key" => "cash", "end_value" => "8800", "color" => nil} = cash
    assert %{"key" => "unclassified", "end_value" => "200"} = unclassified

    assert {values, line} = Map.pop!(growth, "values")

    assert {length(values), hd(values), List.last(values)} ==
             {length(data["dates"]), "1000", "1300"}

    assert line == %{
             "key" => "category:#{w.growth.id}",
             "kind" => "category",
             "id" => w.growth.id,
             "name" => "Growth",
             "color" => "#112233",
             "tree_index" => 0,
             "start_value" => "0",
             "end_value" => "1300",
             "net_flows" => "1000",
             "share" => JSON.decimal(Decimal.div(Decimal.new(1300), Decimal.new(10_300))),
             "change" => nil,
             "members" => []
           }

    series =
      api_data("/api/v1/portfolios/#{w.portfolio.id}/performance?year=#{w.year}&series=true")[
        "series"
      ]

    total = api_data(w.of_portfolio <> "&level=total&sort=change")
    assert {total["level"], total["sort"]} == {"total", "change"}
    assert [%{"values" => values}] = total["bands"]
    assert Enum.zip(total["dates"], values) == Enum.map(series, &{&1["date"], &1["value"]})

    basis = data["computation_basis"]
    assert basis["window"] == window
    assert Map.fetch!(basis, "reference") == nil

    for {key, says} <- [
          {"input_series", "value series"},
          {"level", "category"},
          {"classification", "allocation targets"},
          {"classification", "default"},
          {"merge_rule", "never by id"},
          {"gaps", "counts zero"},
          {"category_change", "category of today"},
          {"assumptions", "change = (end_value − start_value − net_flows) / start_value"}
        ] do
      assert basis[key] =~ says, key
    end
  end

  # User story (ADR-0018):
  # As the operator's agent reading one part of a portfolio,
  # I want its bands narrowed to a view,
  # so that no account outside the view is worth anything under its name.
  #
  # Acceptance criteria:
  # - 500 paid into an account outside the view stand in the portfolio's cash
  #   and not in the view's, whose bands are the view's own and echo it.
  test "a portfolio's bands are narrowed to a view" do
    w = world!()
    outside = %{w | cash: cash!(w.portfolio, "Outside")}
    deposit!(outside, "500", Date.new!(w.year, 6, 1))

    whole = api_data(w.of_portfolio)
    narrowed = api_data(w.of_portfolio <> "&view=#{w.view.id}")
    cash = fn data -> for %{"key" => "cash"} = band <- data["bands"], do: band["end_value"] end

    assert {cash.(whole), cash.(narrowed)} == {["9300"], ["8800"]}
    assert narrowed["bands"] == api_data(w.of_view)["bands"]
    assert narrowed["view"] == %{"id" => w.view.id, "name" => w.view.name}
  end

  # User story (I23, FR-53; ADR-0054 §4):
  # As the operator's agent reading a portfolio, a view or everything,
  # I want the three forms to answer one scope alike,
  # so that the figures I hand on do not depend on the path I asked.
  #
  # Acceptance criteria:
  # - A form names the scope it read, and its basis says which accounts that
  #   is; the bands of one scope are equal.
  # - No basis carries the stored name of the view, the tree or the category: a
  #   stored name is data, never part of a sentence the app writes.
  # - A call that names no level, sort or scale answers what one that names
  #   category, size and value does: the screen's own default moves nothing.
  test "a portfolio, a view and everything answer one scope alike" do
    w = world!()
    read = Map.new([:of_portfolio, :of_view, :of_all], &{&1, api_data(w[&1])})

    for {form, scope, accounts} <- [
          {:of_portfolio, {w.portfolio.id, nil}, ""},
          {:of_view, {nil, w.view.id}, "the view's accounts across all"},
          {:of_all, {nil, nil}, "every account in every portfolio"}
        ] do
      data = read[form]
      assert {form, {data["portfolio_id"], data["view_id"]}} == {form, scope}
      assert {form, data["bands"]} == {form, read.of_portfolio["bands"]}
      assert data["computation_basis"]["input_series"] =~ accounts, "#{form}"

      basis = Jason.encode!(data["computation_basis"])

      for name <- [w.view.name, "Strategy", "Growth"],
          do: refute(basis =~ name, "#{form} #{name}")

      named = api_data(w[form] <> "&level=category&sort=size&scale=value")
      assert {form, Map.delete(named, "as_of")} == {form, Map.delete(data, "as_of")}
    end

    assert read.of_view["view"] == %{"id" => w.view.id, "name" => w.view.name}
  end

  # User story (I23, FR-53):
  # As the operator's agent reading the bands of a view whose screen is
  # computed in a base currency other than EUR,
  # I want to ask the view and the view-less read for that currency,
  # so that I read the figures the stacked chart shows for the same request.
  #
  # Acceptance criteria:
  # - base_currency= takes a code the app supports, echoes it, and converts
  #   every value through the stored rate: at 1.25 each is 1.25 times the EUR
  #   one. Without it both forms answer in EUR.
  # - The basis names the currency answered and the parameter.
  # - A code outside the supported list, lower case included, is a 422 on
  #   base_currency.
  test "the view forms answer in a requested base currency" do
    w = world!()
    put_rate!("MXN", Date.new!(w.year, 1, 1), "1.25")

    for path <- [w.of_view, w.of_all] do
      eur = api_data(path)
      mxn = api_data(path <> "&base_currency=MXN")

      assert {eur["base_currency"], mxn["base_currency"]} == {"EUR", "MXN"}
      assert eur["computation_basis"]["input_series"] =~ "base_currency"
      assert mxn["computation_basis"]["input_series"] =~ "in MXN"

      converted =
        for band <- eur["bands"] do
          {band["key"], Enum.map(band["values"], &(&1 |> Decimal.mult("1.25") |> JSON.decimal()))}
        end

      assert Enum.map(mxn["bands"], &{&1["key"], &1["values"]}) == converted

      for bad <- ["mxn", "XYZ", "EURO", ""] do
        errors = api_errors(path <> "&base_currency=#{bad}")
        assert {path, bad, Map.keys(errors)} == {path, bad, ["base_currency"]}
      end
    end
  end

  # User story (FR-56):
  # As the operator's agent reading one category the way the chart filters it,
  # I want category_id to filter every level, and to name what the tree files
  # nowhere,
  # so that I read the same parts of a category the operator sees.
  #
  # Acceptance criteria:
  # - The answer echoes category_id, the id as a number or `unclassified`, and
  #   the category beside it; the basis says what the filter holds.
  # - At level=category a category with a sub-category answers one band for that,
  #   and one of kind `direct` for its own securities, with its name and no
  #   colour.
  # - category_id=unclassified answers the remainder at every level.
  test "category_id answers the parts of one category, or what is filed nowhere" do
    w = world!()
    large = category!(w.tree, "Large Caps", parent_id: w.growth.id)
    gamma = create_security!(name: "Gamma Corp", ticker: "GMC")
    buy!(w, gamma, quantity: "2", price: "50", date: Date.new!(w.year, 6, 1))
    assign!(gamma, large)

    growth = {w.growth.id, %{"id" => w.growth.id, "name" => "Growth", "color" => "#112233"}}
    [rest, direct] = [{"unclassified", nil}, "direct:#{w.growth.id}"]

    for {level, {id, category}, bands} <- [
          {"total", growth, [{"category:#{w.growth.id}", "1400"}]},
          {"category", growth, [{direct, "1300"}, {"category:#{large.id}", "100"}]},
          {"security", growth,
           [{"security:#{w.alpha.id}", "1300"}, {"security:#{gamma.id}", "100"}]},
          {"total", rest, [{"unclassified", "200"}]},
          {"category", rest, [{"unclassified", "200"}]},
          {"security", rest, [{"security:#{w.beta.id}", "200"}]}
        ] do
      data = api_data(w.of_portfolio <> "&level=#{level}&category_id=#{id}")
      assert {level, data["category_id"], data["category"]} == {level, id, category}

      assert {level, id, Enum.map(data["bands"], &{&1["key"], &1["end_value"]})} ==
               {level, id, bands}

      assert data["computation_basis"]["filter"] =~ "#{id}", "#{level} #{id}"
    end

    data = api_data(w.of_portfolio <> "&category_id=#{w.growth.id}")
    assert data["classification"]["chosen_by"] == "category"
    assert data["computation_basis"]["filter"] =~ "category #{w.growth.id}: the securities"
    assert data["computation_basis"]["level"] =~ "kind direct"

    assert %{"key" => ^direct, "kind" => "direct", "name" => "Growth", "color" => nil} =
             hd(data["bands"])
  end

  # User story (FR-57, I28):
  # As the operator's agent comparing how the parts of a view did,
  # I want each band's own TTWROR as a line, the line one level up beside them
  # and how both count a flow,
  # so that I tell the operator what the chart's TTWROR mode shows, and name the
  # fee of a trade as the reason where a band that holds the view differs from
  # the view's line.
  #
  # Acceptance criteria:
  # - A line carries `returns` aligned with `dates`, null before its first
  #   point, and `ttwror`, its last one. Alpha starts at 0 on the window's
  #   first day and ends at 1300 / 1000 - 1; Beta, priced by its trade alone,
  #   is null before 03-02 and 0 from then on.
  # - `parent` is the scope's own line, the performance read's series.
  # - At the category level cash and unclassified have no line.
  # - The basis names the flows, the start, the selection and the gaps, and
  #   that the parent counts a day's flows as the bands do, a sale at the day's
  #   end (#1706; ADR-0010, amendment of 2026-12-25), with the two differences
  #   from a band that holds the whole view.
  test "scale=ttwror answers each band's own TTWROR as a line" do
    w = world!()
    path = w.of_portfolio <> "&scale=ttwror"
    data = api_data(path <> "&level=security")
    assert {data["scale"], hd(data["dates"])} == {"ttwror", "#{w.year}-01-02"}

    [alpha, beta] = data["bands"]

    assert %{"end_value" => "1300", "ttwror" => "0.3", "returns" => ["0" | _] = returns} = alpha
    assert List.last(returns) == "0.3"
    refute Map.has_key?(alpha, "values")

    {before, from} = Enum.split_while(data["dates"], &(&1 < "#{w.year}-03-02"))

    assert beta["returns"] ==
             Enum.map(before, fn _day -> nil end) ++ Enum.map(from, fn _ -> "0" end)

    assert {alpha["key"], beta["key"]} == {"security:#{w.alpha.id}", "security:#{w.beta.id}"}

    series =
      api_data("/api/v1/portfolios/#{w.portfolio.id}/performance?year=#{w.year}&series=true")[
        "series"
      ]

    assert data["parent"]["returns"] == Enum.map(series, & &1["cumulative_ttwror"])

    assert Enum.map(api_data(path)["bands"], & &1["key"]) == ["category:#{w.growth.id}"]

    basis = data["computation_basis"]

    for key <- ["flows", "start_rule", "selection_rule", "gaps"],
        do: assert(is_binary(basis[key]), key)

    refute Map.has_key?(basis, "merge_rule")

    for {key, says} <- [
          {"flows", "1 + r = (V + out) / (V_prev + in + B)"},
          {"flows", "units brought that came in the same day is not taken off in"},
          {"reference", "it nets and counts the day's flows as the bands do"},
          {"reference", "the view's line has a return on it, the band's has none"},
          {"reference",
           "a band that holds the whole view can differ from it by the fees and taxes of trades"}
        ] do
      assert basis[key] =~ says, "#{key} does not say: #{says}"
    end
  end

  # User story (I23, FR-53):
  # As the operator's agent,
  # I want a wrong parameter refused by name,
  # so that I never read a stack I did not ask for.
  #
  # Acceptance criteria:
  # - A level, sort or scale outside its set, a tree or a category that is
  #   malformed, unknown or of another tree, and an unknown period are each a
  #   422 naming the parameter, on all three forms.
  # - An unknown portfolio or view is a 404, a malformed view= a 422.
  test "refuses a wrong parameter by name" do
    w = world!()
    other = tree!("Other")
    strategy = "classification_id=#{w.tree.id}"

    for {query, field, message} <- [
          {"level=sector", "level", "is invalid: must be one of total, category, security"},
          {"sort=name", "sort", "is invalid: must be one of size, change"},
          {"scale=percent", "scale", "is invalid: must be one of value, ttwror"},
          {"scale=TTWROR", "scale", "is invalid: must be one of value, ttwror"},
          {"classification_id=abc", "classification_id", "is invalid"},
          {"classification_id=999999999", "classification_id", "does not exist"},
          {"category_id=none", "category_id",
           "is invalid: must be a category id or unclassified"},
          {"category_id=Unclassified", "category_id",
           "is invalid: must be a category id or unclassified"},
          {"level=security&category_id=999999999", "category_id", "does not exist"},
          {"level=total&category_id=#{w.growth.id}&classification_id=#{other.id}", "category_id",
           "is not a category of classification_id"},
          {"period=2y", "period", "is invalid"}
        ],
        form <- [:of_portfolio, :of_view, :of_all] do
      [path, _query] = String.split(w[form], "?")
      assert {form, query, api_errors("#{path}?#{query}")} == {form, query, %{field => [message]}}
    end

    assert api_errors(w.of_portfolio <> "&view=abc") == %{"view" => ["is invalid"]}

    for path <- ["/api/v1/portfolios/999999999", "/api/v1/views/999999999"] do
      conn = get(api_conn(), path <> "/performance/bands?" <> strategy)
      assert {path, conn.status} == {path, 404}
    end
  end
end
