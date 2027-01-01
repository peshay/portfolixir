defmodule PortfolixirWeb.PortfolioAccounts.ExchangeRatesTest do
  # The section „Exchange rates“ of Accounts & depots (/portfolios). What a
  # fetch stores is test/portfolixir/fx/rate_sync_test.exs, what is stored per
  # currency test/portfolixir/fx/coverage_test.exs. Every name is synthetic.
  #
  # async: false -- the page's task asks the application's provider, which
  # each test swaps in the application environment.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, cash!: 3, deposit!: 4, put_rate!: 3]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, settle: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Fx.RateSync

  # A provider that tells the test of each request and answers what the test
  # sends back.
  defmodule HeldRates do
    @moduledoc false
    @behaviour Portfolixir.Fx.RateSync.Provider

    @impl true
    def id, do: :held

    @impl true
    def fetch(_opts), do: ask(:latest)

    @impl true
    def fetch_history(_opts), do: ask(:history)

    defp ask(scope) do
      send(Application.fetch_env!(:portfolixir, __MODULE__), {:rates_asked, scope, self()})

      receive do
        {:rates, answer} -> answer
      after
        5_000 -> {:error, :no_answer}
      end
    end
  end

  setup do
    previous = Application.get_env(:portfolixir, RateSync)
    Application.put_env(:portfolixir, RateSync, provider: HeldRates)
    Application.put_env(:portfolixir, HeldRates, self())

    on_exit(fn ->
      Application.put_env(:portfolixir, RateSync, previous)
      Application.delete_env(:portfolixir, HeldRates)
    end)
  end

  @latest "#exchange-rates button[phx-click='sync_rates']"
  @history "#exchange-rates button[phx-click='backfill_rates']"
  @status "#exchange-rates [data-role='rates-status']"
  @result "#exchange-rates [data-role='rates-result']"
  @rows "#exchange-rates tbody tr"

  defp yesterday, do: Date.add(Clock.today(), -1)

  # A dollar account booked from 2024-02-05, with a rate since 2025-03-03, and
  # a franc account with neither a booking nor a rate.
  defp foreign_cash! do
    world = base_world()
    dollars = %{world | cash: cash!(world.portfolio, "Dollar Cash", "USD")}
    cash!(world.portfolio, "Franc Cash", "CHF")
    deposit!(dollars, "60", ~D[2024-02-05], currency: "USD")
    put_rate!("USD", ~D[2025-03-03], "1.05")
    put_rate!("USD", ~D[2025-03-04], "1.0625")
  end

  # A button as the operator meets it: its words, and whether it is off.
  defp button(page, selector),
    do: {text(page, selector), attribute(page, selector, "disabled") != nil}

  defp answer!(page, scope, answer) do
    assert_receive {:rates_asked, ^scope, provider}, 2_000
    send(provider, {:rates, answer})
    settle(page)
  end

  defp rate(currency, date, rate) do
    %{
      base_currency: "EUR",
      quote_currency: currency,
      date: date,
      rate: Decimal.new(rate),
      source: "ecb"
    }
  end

  # User story (#1620; ADR-0062's second amendment of 2027-01-01, point 4):
  # As the operator whose totals leave out what no stored rate converts,
  # I want one place that says what is stored of each currency I use and
  # fetches what is missing,
  # so that I see which of the two fetches helps, and every note about a
  # missing rate can lead there.
  #
  # Acceptance criteria:
  # - Each used currency but the euro has a row: its newest day and rate and
  #   the day its rates begin. Where a booking is older than that day, the row
  #   names the booking's day, which today's rates do not help.
  # - A currency without a stored rate says so.
  # - In German it reads „Wechselkurse“, never „Kurse“ alone.
  test "each used currency says what is stored of it, and what is missing", %{conn: conn} do
    foreign_cash!()
    page = open(conn, "/portfolios")

    assert texts(page, "#exchange-rates thead th") ==
             ["Currency", "Newest day", "1 EUR =", "Stored from"]

    assert texts(page, @rows) == [
             "CHF no rate stored",
             "USD 2025-03-04 1.0625 2025-03-03 first booking 2024-02-05"
           ]

    assert texts(page, "#exchange-rates [data-role='rates-gap']") == ["first booking 2024-02-05"]

    german = conn |> german() |> open("/portfolios")
    assert text(german, "#exchange-rates h2") == "Wechselkurse"
    assert text(german, @latest) == "Heutige Wechselkurse nachladen"
    assert text(german, @history) == "Historische Wechselkurse nachladen"
  end

  # Acceptance criteria:
  # - Without another currency than the euro the section says that no rate is
  #   needed and draws no table.
  test "an instance in euros needs no rate", %{conn: conn} do
    base_world()
    page = open(conn, "/portfolios")

    assert text(page, "#exchange-rates [data-role='rates-none']") ==
             "Every account and booking is in euros: no rate is needed."

    refute has_element?(page, "#exchange-rates table")
  end

  # User story (issues #432, #737, #792; UAT fix rounds):
  # As the operator whose exchange-rate provider counts my requests,
  # I want each fetch to say that it runs, that it is done and when,
  # so that I read what it brought without leaving the page, and an impatient
  # click costs no second request.
  #
  # Acceptance criteria:
  # - While a fetch runs both buttons are off, the pressed one with a spinner
  #   and its word, and an event pushed past them asks the provider nothing.
  # - Then the result says how many rates came and when, both buttons are
  #   ready, and the table shows what is stored now.
  test "each fetch says that it runs and what it brought, and asks once", %{conn: conn} do
    foreign_cash!()
    page = open(conn, "/portfolios")

    for {scope, selector, event, word, rows, said, row} <- [
          {:latest, @latest, "sync_rates", "Fetching…",
           [rate("CHF", yesterday(), "0.95"), rate("GBP", yesterday(), "0.85")],
           ~r/^2 rates stored · \d\d:\d\d$/, "CHF #{yesterday()} 0.95 #{yesterday()}"},
          {:history, @history, "backfill_rates", "Fetching…",
           [rate("CHF", ~D[1999-01-04], "1.6168")], ~r/^1 rate stored · \d\d:\d\d$/,
           "CHF #{yesterday()} 0.95 1999-01-04"}
        ] do
      assert {_words, false} = button(page, selector)
      page |> element(selector) |> render_click()

      assert button(page, selector) == {word, true}
      assert has_element?(page, selector <> " .spinner")
      assert text(page, @status) != ""
      assert {_words, true} = button(page, if(scope == :latest, do: @history, else: @latest))

      page |> with_target("#exchange-rates") |> render_click(event, %{})
      answer!(page, scope, {:ok, rows})
      refute_received {:rates_asked, _scope, _second}

      assert text(page, @result) =~ said
      assert {_words, false} = button(page, @latest)
      assert {_words, false} = button(page, @history)
      assert row in texts(page, @rows)
    end
  end

  # Acceptance criteria:
  # - A fetch the provider does not answer says so as an alert, stores
  #   nothing, and leaves both buttons ready.
  # - A backfill that another run already does (after an import the instance
  #   starts one by itself) says that, since asking again would not help.
  test "a fetch that failed says so, and why where another one runs", %{conn: conn} do
    foreign_cash!()
    page = open(conn, "/portfolios")

    for {scope, selector} <- [latest: @latest, history: @history] do
      {_page, log} =
        with_log(fn ->
          page |> element(selector) |> render_click()
          answer!(page, scope, {:error, :unreachable})
        end)

      assert log =~ ":unreachable"

      assert text(page, @result <> "[role='alert']") ==
               "The provider of the exchange rates did not answer. Nothing was stored."

      assert {_words, false} = button(page, selector)
    end

    other = Task.async(fn -> RateSync.backfill() end)
    assert_receive {:rates_asked, :history, provider}, 2_000
    page |> element(@history) |> render_click()
    settle(page)

    assert text(page, @result) ==
             "The historical rates are already being fetched. They are here the next time the page opens."

    send(provider, {:rates, {:ok, []}})
    Task.await(other)
  end
end
