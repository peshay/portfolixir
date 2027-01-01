defmodule PortfolixirWeb.LoadMore do
  @moduledoc """
  The foot of a list that opens with its newest entries (#1517, #1505): how
  many of how many are shown, and the button that loads the next ones. The
  transaction history and the predictions list use it, so a long list goes on
  in the same way on each page. There are no page numbers: an entry is found
  by a filter, and the count is the filter's.

  A list that fits into one step has no foot. Once everything is loaded the
  button goes and the count stays; it is a status, so a load is announced.
  The page reads the entries, holds no more than it shows, and moves the
  focus to the first entry a load brought.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  @step 100

  @doc "How many entries such a list opens with, and how many more a load brings."
  def step, do: @step

  attr(:id, :string, required: true)
  attr(:shown, :integer, required: true)
  attr(:total, :integer, required: true)
  attr(:event, :string, required: true, doc: "the event that loads the next step")
  slot(:inner_block, required: true, doc: "the count, each figure written by `Format.count/2`")

  def load_more(assigns) do
    assigns = assign(assigns, :next, min(@step, assigns.total - assigns.shown))

    ~H"""
    <div :if={@total > step()} id={@id} class="load-more">
      <p role="status"><%= render_slot(@inner_block) %></p>
      <button :if={@next > 0} type="button" class="button" phx-click={@event}>
        <%= ngettext("Load one more", "Load %{count} more", @next) %>
      </button>
    </div>
    """
  end
end
