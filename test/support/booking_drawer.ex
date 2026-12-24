defmodule PortfolixirWeb.BookingDrawer do
  @moduledoc """
  The booking drawer of the transactions page, used as the operator uses it:
  a change and a save send every field the form holds, as the browser does,
  and only values it offers.

  Every function that acts answers the view.
  """
  import Phoenix.LiveViewTest

  alias Phoenix.LiveViewTest.View
  alias PortfolixirWeb.PageHelpers

  @form "#transaction-form"

  @type fields :: keyword() | %{optional(atom()) => term()}

  @doc "Presses \"Record transaction\" above the history."
  @spec record(View.t()) :: View.t()
  def record(view), do: click(view, "#open-booking")

  @doc "Chooses \"Edit\" in the menu of the row of `booking`."
  @spec edit(View.t(), %{id: pos_integer()}) :: View.t()
  def edit(view, %{id: id}), do: view |> click("#tx-kebab-#{id}") |> click("#tx-edit-#{id}")

  @doc "Presses \"Cancel\"."
  @spec cancel(View.t()) :: View.t()
  def cancel(view), do: click(view, "#booking-cancel")

  @doc "Sets `field` to `value`; the form's change event names the field."
  @spec change(View.t(), atom(), term()) :: View.t()
  def change(view, field, value), do: change(view, [{field, value}])

  @doc """
  Sets several `fields` with one change event, which names the last of them.
  For fields that do not follow each other: where one moves another, or the
  form gains one, change them one after the other.
  """
  @spec change(View.t(), keyword()) :: View.t()
  def change(view, fields) do
    {last, _value} = List.last(fields)

    view
    |> form(@form, transaction: values(fields))
    |> render_change(%{"_target" => ["transaction", to_string(last)]})

    view
  end

  @doc "Saves the form as it stands, with `fields` over its values."
  @spec save(View.t(), fields()) :: View.t()
  def save(view, fields \\ []) do
    view |> form(@form, transaction: values(fields)) |> render_submit()
    view
  end

  @doc "The names of the form's fields, hidden ones included, in its order."
  @spec fields(View.t()) :: [String.t()]
  def fields(view) do
    for name <- view |> controls("[name^='transaction[']") |> Floki.attribute("name"),
        do: name |> String.trim_leading("transaction[") |> String.trim_trailing("]")
  end

  @doc "What the input `field` holds; `nil` when it is empty."
  @spec input(View.t(), atom()) :: String.t() | nil
  def input(view, field) do
    case PageHelpers.attribute(view, "#{@form} input[name='transaction[#{field}]']", "value") do
      "" -> nil
      value -> value
    end
  end

  @doc "The options of the select `field`: each value with its text."
  @spec choices(View.t(), atom()) :: [{String.t(), String.t()}]
  def choices(view, field) do
    for option <- controls(view, "select[name='transaction[#{field}]'] option") do
      [value] = Floki.attribute(option, "value")
      {value, PageHelpers.text(option)}
    end
  end

  @doc """
  What the page says about the last save, without the word for its severity
  and the control that dismisses it; `""` when it says nothing.
  """
  @spec said(View.t()) :: String.t()
  def said(view) do
    view
    |> PageHelpers.document()
    |> Floki.find("#transactions-result .data-note__body")
    |> Floki.filter_out("button")
    |> PageHelpers.text()
  end

  defp click(view, selector) do
    view |> element(selector) |> render_click()
    view
  end

  defp controls(view, selector),
    do: view |> PageHelpers.document() |> Floki.find("#{@form} #{selector}")

  defp values(fields), do: Map.new(fields, fn {field, value} -> {field, to_string(value)} end)
end
