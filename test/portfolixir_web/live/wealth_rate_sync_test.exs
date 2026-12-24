defmodule PortfolixirWeb.WealthRateSyncTest do
  # „Sync exchange rates“ in the note of Wealth's data quality section that
  # names a position without a rate (/portfolio). What a sync stores is
  # test/portfolixir/fx/rate_sync_test.exs.
  #
  # async: false -- the page's task asks the application's provider, which
  # each test swaps in the application environment.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, cash!: 3, create_security!: 1, delivery!: 6, deposit!: 4, put_quote!: 3]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, settle: 1, text: 2]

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
    def fetch(_opts) do
      send(Application.fetch_env!(:portfolixir, __MODULE__), {:rates_asked, self()})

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

    world = base_world()
    share = create_security!(name: "Dollar Share", currency: "USD")
    delivery!(world, "inbound_delivery", share, "5", yesterday(), currency_code: "USD")
    put_quote!(share, yesterday(), "120")

    dollars = cash!(world.portfolio, "Dollar Cash", "USD")
    deposit!(%{world | cash: dollars}, "60", yesterday(), currency: "USD")
    :ok
  end

  defp yesterday, do: Date.add(Clock.today(), -1)

  @note "[data-role='dq-missing-fx']"
  @button @note <> " button[phx-click='sync_rates']"
  @result "[data-role='fx-sync-result']"

  # The button as the operator meets it: its words, and whether it is off.
  defp button(page), do: {text(page, @button), attribute(page, @button, "disabled") != nil}

  defp answer!(page, answer) do
    assert_receive {:rates_asked, provider}, 2_000
    send(provider, {:rates, answer})
    settle(page)
  end

  defp rate(currency, rate) do
    %{
      base_currency: "EUR",
      quote_currency: currency,
      date: yesterday(),
      rate: Decimal.new(rate),
      source: "auto"
    }
  end

  # User story (issues #432, #792; UAT fix rounds; #1366, the lifecycle
  # audit's #32; ADR-0059 §9):
  # As a local portfolio maintainer with a position and an account no stored
  # rate converts, whose exchange-rate provider counts my requests,
  # I want the note about it to fetch the rates, and to say that it runs, that
  # it is done and when,
  # so that the totals are whole without leaving the page or waiting for the
  # background sync, and an impatient click costs no second request.
  #
  # Acceptance criteria:
  # - While the sync runs the button is off with a spinner and "Syncing…", and
  #   the event pushed past it asks the provider nothing.
  # - Then the button confirms for a moment, still off, beside the number of
  #   rates and the time, and is ready again.
  # - A sync that brings the missing rate settles the notes: the totals count
  #   the position and the account, and nothing is said to be left out.
  test "the button says that the sync runs and that it is done, and asks once", %{conn: conn} do
    page = open(conn, "/portfolio")
    assert has_element?(page, "[data-role='dq-unvalued-cash']", "Dollar Cash (60.00 USD)")
    assert button(page) == {"Sync exchange rates", false}

    page |> element(@button) |> render_click()
    assert button(page) == {"Syncing…", true}
    assert has_element?(page, @button <> " .spinner")
    assert text(page, "[data-role='fx-sync-status']") == "Syncing exchange rates…"

    render_click(page, "sync_rates", %{})
    answer!(page, {:ok, [rate("CHF", "0.95"), rate("GBP", "0.85")]})
    refute_received {:rates_asked, _second}

    assert button(page) == {"✓ Up to date", true}
    assert text(page, @result) =~ ~r/^2 rates updated · \d\d:\d\d$/

    # The confirmation ends by a timer.
    send(page.pid, :clear_fx_flash)
    assert button(page) == {"Sync exchange rates", false}

    page |> element(@button) |> render_click()
    answer!(page, {:ok, [rate("USD", "1.2")]})
    refute has_element?(page, "#portfolio-data-quality")
    # 5 × 120 USD and 60 USD at 1.2.
    assert text(page, "#kpi-total strong") == "550.00 EUR"
  end

  # User story (issue #432, UAT fix round):
  # As the operator whose exchange-rate provider cannot be reached,
  # I want the page to say so where I asked, and the button ready at once,
  # so that I can try again and never read a failed sync as a done one.
  test "a failed sync says so beside the button, which is ready again", %{conn: conn} do
    page = open(conn, "/portfolio")

    {_page, log} =
      with_log(fn ->
        page |> element(@button) |> render_click()
        answer!(page, {:error, :unreachable})
      end)

    assert log =~ "fx rate fetch failed via #{inspect(HeldRates)}: :unreachable"
    assert button(page) == {"Sync exchange rates", false}
    assert text(page, @result <> "[role='alert']") =~ "Couldn't reach the exchange-rate provider."
  end
end
