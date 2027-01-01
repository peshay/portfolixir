defmodule Portfolixir.JournalTest do
  # ADR-0017 (FR-28, NFR-2; risk tier: audit, ADR-0036): what a journaled
  # write records, over the contexts that write a row, a set or many rows at
  # once. A booking's entries are in `journal/ledger_journal_test.exs`, those
  # of a delete that takes memberships with it in `lifecycle/delete_test.exs`.
  # Every name and figure is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, fingerprint: 0, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, bucket!: 1, create_security!: 1, portfolio!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Journal
  alias Portfolixir.Journal.Serializer
  alias Portfolixir.Portfolios

  defp agent, do: Actor.api_token_rw("synthetic-agent")
  defp stored(%schema{id: id}), do: Serializer.snapshot(Repo.get!(schema, id))

  # User story:
  # As the operator who lets an agent write,
  # I want every committed write of a security, a portfolio or an account
  # recorded with who made it and the row before and after,
  # so that any create, edit or deletion is attributable and can be read back.
  #
  # Acceptance criteria:
  # - A create, an update and a delete leave exactly one entry each, under the
  #   resource's code and id and the actor of that write.
  # - A create has no before-image, a delete no after-image (ADR-0017,
  #   amendment of 2026-11-04); every other image is the row as stored.
  test "a create, an update and a delete leave one entry each, with the row before and after" do
    world = base_world()

    for {resource, create, attrs, update, delete} <- [
          {"security", &Catalog.create_security/2,
           %{name: "Kestrel ETF", currency_code: "EUR", asset_class: "etf"},
           &Catalog.update_security/3, &Catalog.delete_security/2},
          # A portfolio has no delete.
          {"portfolio", &Portfolios.create_portfolio/2,
           %{name: "Kestrel Household", base_currency_code: "EUR"},
           &Portfolios.update_portfolio/3, nil},
          {"cash_account", &Portfolios.create_cash_account/2,
           %{name: "Kestrel Cash", currency_code: "EUR", portfolio_id: world.portfolio.id},
           &Portfolios.update_cash_account/3, &Portfolios.delete_cash_account/2},
          {"securities_account", &Portfolios.create_securities_account/2,
           %{
             name: "Kestrel Depot",
             portfolio_id: world.portfolio.id,
             cash_account_id: world.cash.id
           }, &Portfolios.update_securities_account/3, &Portfolios.delete_securities_account/2}
        ] do
      mark = journal_mark()

      {:ok, record} = create.(agent(), attrs)
      created = stored(record)
      {:ok, renamed} = update.(Actor.owner_ui(), record, %{name: "Renamed"})
      updated = stored(record)
      assert {resource, created["name"], updated["name"]} == {resource, attrs.name, "Renamed"}
      if delete, do: {:ok, _deleted} = delete.(Actor.system_job("tidy"), renamed)

      expected = [
        {:create, {:api_token_rw, "synthetic-agent"}, nil, created},
        {:update, {:owner_ui, nil}, created, updated}
      ]

      expected =
        if delete,
          do: expected ++ [{:delete, {:system_job, "tidy"}, updated, nil}],
          else: expected

      written = entries_since(mark)

      assert {resource,
              for(
                e <- written,
                do: {e.operation, {e.actor_type, e.actor_label}, e.before, e.after}
              )} ==
               {resource, expected}

      assert Enum.uniq(for e <- written, do: {e.resource_type, e.resource_id, e.scenario_id}) ==
               [{resource, to_string(record.id), nil}]
    end
  end

  # Acceptance criteria (the same story):
  # - A write its changeset refuses changes no row and leaves no entry.
  test "a refused write leaves neither a row nor an entry" do
    security = create_security!(name: "Kestrel ETF")
    portfolio = portfolio!("Kestrel Household")
    before = fingerprint()

    for {what, write} <- [
          {"a security without a name", fn -> Catalog.create_security(agent(), %{name: ""}) end},
          {"an unknown asset class",
           fn -> Catalog.update_security(agent(), security, %{asset_class: "not_a_class"}) end},
          {"a portfolio without a name",
           fn -> Portfolios.create_portfolio(agent(), %{name: ""}) end},
          {"a portfolio renamed to nothing",
           fn -> Portfolios.update_portfolio(agent(), portfolio, %{name: ""}) end}
        ] do
      assert {^what, {:error, %Ecto.Changeset{}}} = {what, write.()}
      assert {what, fingerprint()} == {what, before}
    end
  end

  # User story (ADR-0017):
  # As an operator who trusts the journal to be complete,
  # I want a write whose entry cannot be stored to fail with it,
  # so that no change of my data stands without a record of it.
  #
  # Acceptance criteria:
  # - A security is written under an entry that names no kind of record: the
  #   answer is the entry's refusal, and neither of the two is stored.
  test "a write whose entry is refused is taken back with it" do
    attrs = %{name: "Unrecorded Co", currency_code: "EUR", asset_class: "equity"}
    before = fingerprint()

    answer =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:security, Security.changeset(%Security{}, attrs))
      |> Journal.record(agent(), resource_type: "", operation: :create, source: :security)
      |> Repo.transaction()

    assert {:error, :journal_entry, refused, %{security: _written}} = answer
    assert errors_on(refused) == %{resource_type: ["can't be blank"]}
    assert fingerprint() == before
  end

  describe "the bulk asset class" do
    # User story:
    # As the operator moving securities between asset classes in bulk,
    # I want each security's previous asset class in the journal,
    # so that a mistaken bulk move can be read back and undone.
    #
    # Acceptance criteria:
    # - The write is one aggregate `update` entry: it names no single row, and
    #   holds the ids, the class they were given and how many rows changed.
    # - Its before-image names every affected security with the class it had,
    #   none included.
    # - `nil` sends them back to the inferred class; another security keeps
    #   its own.
    test "is one entry with the class each security had" do
      [equity, bond, inferred, other] =
        for {name, class} <- [
              {"Kestrel Industrial", "equity"},
              {"Lockstep Rail 2031", "bond"},
              {"Unclassed Paper", nil},
              {"Bystander Fund", "fund"}
            ],
            do: create_security!(name: name, ticker: nil, asset_class: class)

      ids = [equity.id, bond.id, inferred.id]
      mark = journal_mark()

      assert Catalog.set_asset_class(agent(), ids, "warrant") == 3
      assert Catalog.set_asset_class(agent(), [bond.id], nil) == 1

      had = fn pairs ->
        for {security, class} <- pairs,
            do: %{"security_id" => security.id, "asset_class" => class}
      end

      assert [bulk, cleared] = entries_since(mark)

      for {entry, ids, class, prior} <- [
            {bulk, ids, "warrant", had.([{equity, "equity"}, {bond, "bond"}, {inferred, nil}])},
            {cleared, [bond.id], nil, had.([{bond, "warrant"}])}
          ] do
        assert {entry.resource_type, entry.operation, entry.resource_id, entry.actor_type} ==
                 {"security", :update, nil, :api_token_rw}

        assert Map.take(entry.after, ~w(asset_class security_ids updated_count)) ==
                 %{"asset_class" => class, "security_ids" => ids, "updated_count" => length(ids)}

        assert entry.before["asset_classes"] == prior
      end

      assert for(s <- [equity, bond, inferred, other], do: Repo.reload!(s).asset_class) ==
               ["warrant", nil, "warrant", "fund"]
    end

    # User story (#1494, N-06):
    # As the operator whose securities carry an asset class,
    # I want the bulk setter to check the code before it writes,
    # so that no caller stores a value the per-row writer refuses.
    #
    # Acceptance criteria:
    # - A group's key, an unknown code or a value that is no code answers
    #   {:error, :invalid_asset_class}, for an empty id list too.
    # - A code of the set over no ids answers 0.
    # - None of them changes a row or leaves an entry.
    test "a code outside the set, or no ids, writes and journals nothing" do
      security = create_security!(name: "Kestrel Industrial", asset_class: "equity")
      before = fingerprint()
      refused = {:error, :invalid_asset_class}

      for {what, ids, code, answer} <- [
            {"a group's key", [security.id], "leverage_products", refused},
            {"another group's key", [security.id], "investment_products", refused},
            {"an unknown code", [security.id], "not_a_real_class", refused},
            {"no text", [security.id], :etf, refused},
            {"an unknown code over no ids", [], "not_a_real_class", refused},
            {"a code over no ids", [], "etf", 0},
            {"no class over no ids", [], nil, 0}
          ] do
        assert {what, Catalog.set_asset_class(agent(), ids, code)} == {what, answer}
      end

      assert fingerprint() == before
    end
  end

  # User story (ADR-0017, amendment of 2026-11-04, #1378):
  # As the agent reading the audit journal,
  # I want a set's delete (a position's bucket override cleared, a range of
  # manual quotes released) to say that nothing stands after it,
  # so that an emptied set is not mistaken for a set that still stands.
  #
  # Acceptance criteria:
  # - Clearing a position's override stores `after: null`; its `before` is the
  #   set as stored, naming the position.
  # - Releasing manual quotes stores `after: null`; its `before` is the rows
  #   it released.
  test "a set's delete stores nothing after it and the stored set before it" do
    world = base_world()
    family = bucket!("Family")
    security = create_security!(name: "Kestrel ETF")

    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, security, [family.id])

    {:ok, _} =
      Catalog.upsert_quotes(agent(), security.id, [%{"date" => "2026-03-02", "close" => "42.50"}])

    mark = journal_mark()
    assert :ok = Buckets.clear_position_override(agent(), world.depot, security)

    assert {:ok, %{released: [~D[2026-03-02]]}} =
             Catalog.release_manual_quotes(agent(), security.id, ~D[2026-03-01], ~D[2026-03-05])

    assert [override, release] = entries_since(mark)

    assert {override.resource_type, override.operation, override.after} ==
             {"position_bucket_override", :delete, nil}

    assert override.before == %{
             "id" => nil,
             "securities_account_id" => world.depot.id,
             "security_id" => security.id,
             "bucket_ids" => [family.id]
           }

    assert {release.resource_type, release.operation, release.after} ==
             {"security_quotes", :delete, nil}

    assert release.resource_id == to_string(security.id)
    assert release.before["security_id"] == security.id

    assert [%{"date" => "2026-03-02", "source" => "manual", "close" => close}] =
             release.before["quotes"]

    assert Decimal.equal?(close, "42.50")
  end

  # User story (#1503, N-26):
  # As the operator and the agent reading a page of the journal,
  # I want its images bounded in bytes together, the largest left out first,
  # so that a page is answered whatever the journal holds.
  #
  # Acceptance criteria:
  # - The bound counts the JSON text of both images; a page that reaches it
  #   exactly is whole.
  # - A small entry never loses its images to a large one before it; of equals
  #   the page's order decides. The answer keeps the order of the page.
  # - An entry left out has no image, the bytes of each, and whether it would
  #   fit a page alone.
  test "the images of a page fit its bytes, the largest left out first" do
    image = fn bytes -> if bytes, do: %{"n" => String.duplicate("x", bytes - 9)} end

    ids =
      for {key, before, now} <- [
            {:large, 60, 60},
            {:first_equal, nil, 40},
            {:second_equal, 40, nil},
            {:small, 10, 10}
          ],
          into: %{} do
        row = %{actor_type: :owner_ui, operation: :upsert, resource_type: "setting"}

        entry =
          struct!(Journal.Entry, Map.merge(row, %{before: image.(before), after: image.(now)}))

        {Repo.insert!(entry).id, {key, before, now}}
      end

    page = Journal.list_entries(resource_type: "setting", order: :asc, images: false)
    assert Enum.map(page, & &1.id) == ids |> Map.keys() |> Enum.sort()
    assert Enum.all?(page, &(&1.before == nil and &1.after == nil))

    for {max_bytes, whole} <- [
          {220, [:large, :first_equal, :second_equal, :small]},
          {219, [:first_equal, :second_equal, :small]},
          {100, [:first_equal, :second_equal, :small]},
          {99, [:first_equal, :small]},
          {20, [:small]},
          {19, []}
        ] do
      answer = Journal.load_images(page, max_bytes)
      assert Enum.map(answer, & &1.id) == Enum.map(page, & &1.id)

      for entry <- answer do
        {key, before, now} = ids[entry.id]
        row = "#{key} on a page of #{max_bytes} bytes"

        if key in whole do
          assert {entry.before, entry.after, entry.omitted} == {image.(before), image.(now), nil},
                 row
        else
          fits_alone = (before || 0) + (now || 0) <= max_bytes

          assert {entry.before, entry.after, entry.omitted} ==
                   {nil, nil, %{before_bytes: before, after_bytes: now, fits_alone: fits_alone}},
                 row
        end
      end
    end

    assert Journal.load_images([], 1) == []
  end
end
