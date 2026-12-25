defmodule PortfolixirWeb.TaxFormAddressTest do
  # The Tax page's two forms opened by an address: `/tax?form=statement` and
  # `/tax?form=order`, as a dashboard widget's link names them. The forms
  # themselves stand in tax_live_test.exs. Synthetic data only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.TaxFixtures, only: [statement!: 4]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, text: 2, texts: 2]

  alias Portfolixir.Repo
  alias Portfolixir.Tax.AllowanceOrder
  alias Portfolixir.Tax.StatementSnapshot

  @scope "holder=Owner&year=2024"

  # A statement the page's year 2024 lists; the page opens on another year by
  # itself.
  defp stored_statement! do
    statement!("Owner", "Fairview Bank", ~D[2024-11-20], %{
      allowance_granted: "500.00",
      allowance_used: "120.00"
    })
  end

  defp stored,
    do: {Repo.aggregate(StatementSnapshot, :count), Repo.aggregate(AllowanceOrder, :count)}

  # Each form's disclosure: whether its panel shows, what its button announces.
  defp forms(source) do
    page = document(source)

    for form <- ["statement", "order"] do
      panel = "tax-#{form}-panel"
      shown? = attribute(page, "##{panel}", "hidden") == nil
      {form, shown?, attribute(page, "button[aria-controls='#{panel}']", "aria-expanded")}
    end
  end

  @both_closed [{"statement", false, "false"}, {"order", false, "false"}]

  defp press(view, form),
    do: view |> element("button[aria-controls='tax-#{form}-panel']") |> render_click()

  defp save_statement(view) do
    view
    |> form("#tax-statement-form", %{
      "statement" => %{
        "institution" => "Fairview Bank",
        "tax_year" => "2024",
        "as_of" => "2024-12-31",
        "taxable_income" => "80.00",
        "allowance_granted" => "500.00",
        "allowance_used" => "80.00"
      }
    })
    |> render_submit()
  end

  defp save_order(view, amount) do
    view
    |> form("#tax-order-form", %{
      "order" => %{"institution" => "Fairview Bank", "amount_granted" => amount}
    })
    |> render_submit()
  end

  # How a patch writes the history: `assert_patch/2` matches the client proxy's
  # message on its address alone, and that message carries the patch's `kind`
  # too (`:replace` or `:push`), as the browser's client receives it.
  defp patch_kind(view, to) do
    %{proxy: {ref, topic, _}} = view
    assert_receive {^ref, {:patch, ^topic, %{to: ^to, kind: kind}}}
    kind
  end

  # User story:
  # As the operator who followed a dashboard's link to record a statement or an
  # allowance order,
  # I want the Tax page to open with that form open and its first field focused,
  # for the taxpayer and year I came from,
  # so that I start typing at once instead of finding the disclosure.
  #
  # Acceptance criteria:
  # - The form the address names is open and its button says so; the other is
  #   closed.
  # - Its first field is the one the page brings into view and focuses.
  # - `holder` and `year` select the page's scope as without a form, and the
  #   statement form is filled in with both.
  # - Opening writes nothing.
  test "an address opens the form it names, for its taxpayer and year", %{conn: conn} do
    statement = stored_statement!()

    for {form, forms, first_field} <- [
          {"statement", [{"statement", true, "true"}, {"order", false, "false"}],
           "tax-statement-holder"},
          {"order", [{"statement", false, "false"}, {"order", true, "true"}],
           "tax-order-institution"}
        ] do
      view = open(conn, "/tax?form=#{form}&#{@scope}")
      page = document(view)

      assert forms(page) == forms, form
      assert texts(page, "[data-role='tax-years'] .is-active") == ["2024"], form
      assert has_element?(view, "#tax-statement-#{statement.id}"), form
      assert [first | _] = Floki.find(page, "#tax-#{form}-form input"), form
      assert attribute(first, "input", "id") == first_field, form
      assert_push_event(view, "focus-into-view", %{id: ^first_field})
    end

    page = conn |> open("/tax?form=statement&#{@scope}") |> document()
    assert attribute(page, "#tax-statement-holder", "value") == "Owner"
    assert attribute(page, "input[name='statement[tax_year]']", "value") == "2024"

    assert stored() == {1, 0}
  end

  # User story:
  # As the operator who mistyped such an address,
  # I want the page as it is without a form,
  # so that a value it does not know opens and focuses nothing.
  test "an unknown form opens the page as it is", %{conn: conn} do
    stored_statement!()

    opened =
      for form <- ["new", "Statement", "statement ", "", "order;statement"] do
        {form, open(conn, "/tax?" <> URI.encode_query(form: form) <> "&" <> @scope)}
      end

    # Every page is open now, so the first look's wait covers them all.
    for {{form, view}, wait} <- Enum.zip(opened, [100, 0, 0, 0, 0]) do
      refute_push_event(view, "focus-into-view", %{id: _id}, wait)
      page = document(view)
      assert forms(page) == @both_closed, inspect(form)
      assert texts(page, "[data-role='tax-years'] .is-active") == ["2024"], inspect(form)
    end
  end

  # User story:
  # As the operator who opened the allowance-order form for one taxpayer and
  # year,
  # I want the form to name both,
  # so that I see for whom and which year I record it although the page's switch
  # lies above the window on a phone.
  #
  # Acceptance criteria:
  # - The form reads "For <taxpayer> · tax year <year>".
  # - The taxpayer is stored text: escaped, and isolated in `<bdi>`.
  test "the allowance-order form names its taxpayer and tax year", %{conn: conn} do
    for {holder, year} <- [{"Guest", 2025}, {"Family", 2023}, {"<i>Guest</i>", 2025}] do
      address = "/tax?" <> URI.encode_query(form: "order", holder: holder, year: year)
      scope = conn |> open(address) |> node!("#tax-order-form #tax-order-scope")

      assert text(scope, sep: "") == "For #{holder} · tax year #{year}"
      assert text(scope, "bdi") == holder
    end
  end

  # User story:
  # As the operator who saved from the address a dashboard's link opened,
  # I want the page to leave that address, and the browser's back to lead where
  # I came from,
  # so that neither a reload nor a step back opens the form I just saved.
  #
  # Acceptance criteria:
  # - A save closes the form and patches to the address without `form`, which
  #   replaces the form's address in the history.
  # - A refused order keeps the address and the form.
  # - A save from a form its button opened, on an address without `form`, is a
  #   step of its own in the history.
  test "a save from a form's address replaces that address", %{conn: conn} do
    view = open(conn, "/tax?form=statement&#{@scope}")
    save_statement(view)
    assert patch_kind(view, "/tax?#{@scope}") == :replace
    assert forms(view) == @both_closed

    view = open(conn, "/tax?form=order&#{@scope}")
    save_order(view, "x")
    refute_patched(view, "/tax?#{@scope}")
    assert forms(view) == [{"statement", false, "false"}, {"order", true, "true"}]
    assert stored() == {1, 0}

    save_order(view, "800.00")
    assert patch_kind(view, "/tax?#{@scope}") == :replace
    assert forms(view) == @both_closed

    assert [%AllowanceOrder{holder: "Owner", institution: "Fairview Bank", tax_year: 2024}] =
             Repo.all(AllowanceOrder)
  end

  test "a save from a form its button opened is a step in the history", %{conn: conn} do
    view = open(conn, "/tax?#{@scope}")

    press(view, "statement")
    save_statement(view)
    assert patch_kind(view, "/tax?#{@scope}") == :push

    press(view, "order")
    save_order(view, "500.00")
    assert patch_kind(view, "/tax?#{@scope}") == :push
  end
end
