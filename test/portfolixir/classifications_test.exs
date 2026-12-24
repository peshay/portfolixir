defmodule Portfolixir.ClassificationsTest do
  # group: :builtin_classifications -- the async modules that seed the
  # built-in trees never run at the same time (#1047). The seed inserts the
  # "asset_class" and "currency" classifications, whose key is unique
  # (classifications_key_index), and a sandboxed test never commits: a
  # module seeding beside another one waited on the other's uncommitted row
  # until that test ended. The key is the seed's, so no fixture of a test's
  # own avoids it. ExUnit starts a group once every ungrouped async module has
  # been dispatched: the group's modules run one at a time near the end of
  # the async phase, beside the async modules still running then, where
  # `async: false` would run each after the async phase, alone.
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Classification

  # User story:
  # As a portfolio maintainer (and the LLM over MCP),
  # I want classification trees — including built-in asset-class and currency
  # trees that are filled in automatically — into which securities are sorted,
  # so that I can organise holdings like folders without hand-maintaining the
  # groupings I can already derive.

  defp security!(attrs) do
    base = %{name: "Arbolia", ticker_symbol: "ARBL", currency_code: "USD", asset_class: "equity"}

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), Map.merge(base, attrs))

    security
  end

  defp tree(trees, key) do
    Enum.find(trees, fn %{classification: classification} -> classification.key == key end)
  end

  defp category(tree, key) do
    Enum.find(tree.categories, &(&1.key == key))
  end

  defp infer(name) do
    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{name: name, currency_code: "EUR"})

    security.asset_class
  end

  test "seeds built-in trees and derives assignments from security data" do
    Classifications.ensure_builtins()

    security = security!(%{currency_code: "USD", asset_class: "equity"})

    trees = Classifications.list_trees()

    asset = tree(trees, "asset_class")
    assert asset.classification.built_in
    assert asset.classification.name == "Asset class"

    equity = category(asset, "equity")
    assert equity
    assert %{security_id: security.id, category_id: equity.id} in asset.assignments

    currency = tree(trees, "currency")
    usd = category(currency, "USD")
    assert %{security_id: security.id, category_id: usd.id} in currency.assignments
  end

  test "built-in trees are locked against editing" do
    Classifications.ensure_builtins()
    security = security!(%{})
    asset = Classifications.get_classification_by_key("asset_class")
    equity = Classifications.list_trees() |> tree("asset_class") |> category("equity")

    assert {:error, :builtin_locked} =
             Classifications.update_classification(Portfolixir.Actor.owner_ui(), asset, %{
               name: "X"
             })

    assert {:error, :builtin_locked} =
             Classifications.delete_classification(Portfolixir.Actor.owner_ui(), asset)

    assert {:error, :builtin_locked} =
             Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
               classification_id: asset.id,
               name: "X"
             })

    assert {:error, :builtin_locked} =
             Classifications.assign_security(
               Portfolixir.Actor.owner_ui(),
               security.id,
               asset.id,
               equity.id
             )
  end

  test "supports custom trees with categories and security assignments" do
    security = security!(%{})

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "My Strategy"})

    {:ok, core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core",
        color: "#7C3AED"
      })

    {:ok, satellite} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Satellite"
      })

    assert core.color == "#7c3aed"

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        core.id
      )

    custom = Classifications.list_trees() |> tree(nil)
    assert %{security_id: security.id, category_id: core.id} in custom.assignments

    # Re-assigning replaces the single slot for this (security, classification).
    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        satellite.id
      )

    custom = Classifications.list_trees() |> tree(nil)
    assert [%{security_id: _, category_id: category_id}] = custom.assignments
    assert category_id == satellite.id

    assert {:ok, 1} =
             Classifications.unassign_security(
               Portfolixir.Actor.owner_ui(),
               security.id,
               classification.id
             )

    custom = Classifications.list_trees() |> tree(nil)
    assert custom.assignments == []
  end

  test "rejects assigning a security to a category from another classification" do
    security = security!(%{})
    {:ok, a} = Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "A"})
    {:ok, b} = Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "B"})

    {:ok, b_category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: b.id,
        name: "B1"
      })

    assert {:error, :category_mismatch} =
             Classifications.assign_security(
               Portfolixir.Actor.owner_ui(),
               security.id,
               a.id,
               b_category.id
             )
  end

  test "assigns and unassigns many securities at once" do
    one = security!(%{name: "One", ticker_symbol: "ONE"})
    two = security!(%{name: "Two", ticker_symbol: "TWO"})
    three = security!(%{name: "Three", ticker_symbol: "THREE"})

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    cid = classification.id

    {:ok, core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: cid,
        name: "Core"
      })

    {:ok, satellite} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: cid,
        name: "Satellite"
      })

    all_ids = [one.id, two.id, three.id]

    assert {:ok, 3} =
             Classifications.assign_securities(
               Portfolixir.Actor.owner_ui(),
               all_ids,
               cid,
               core.id
             )

    custom = Classifications.list_trees() |> tree(nil)
    assert length(custom.assignments) == 3
    assert Enum.all?(custom.assignments, &(&1.category_id == core.id))

    # Re-assigning the same pair moves it (upsert), it does not duplicate.
    pair = [one.id, two.id]

    assert {:ok, 2} =
             Classifications.assign_securities(
               Portfolixir.Actor.owner_ui(),
               pair,
               cid,
               satellite.id
             )

    custom = Classifications.list_trees() |> tree(nil)
    assert length(custom.assignments) == 3
    by_security = Map.new(custom.assignments, &{&1.security_id, &1.category_id})
    assert by_security[one.id] == satellite.id
    assert by_security[three.id] == core.id

    assert {:ok, 2} =
             Classifications.unassign_securities(
               Portfolixir.Actor.owner_ui(),
               [one.id, three.id],
               cid
             )

    custom = Classifications.list_trees() |> tree(nil)
    assert [%{security_id: security_id}] = custom.assignments
    assert security_id == two.id
  end

  test "bulk assign rejects built-in classifications" do
    security = security!(%{})
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")

    assert {:error, :builtin_locked} =
             Classifications.assign_securities(
               Portfolixir.Actor.owner_ui(),
               [security.id],
               asset.id,
               0
             )
  end

  test "seeds asset-class categories with distinct default colors" do
    Classifications.ensure_builtins()

    asset = Classifications.list_trees() |> tree("asset_class")

    equity = category(asset, "equity")
    bond = category(asset, "bond")

    assert equity.color == "#2563eb"
    refute equity.color == bond.color
  end

  # User story (E25 S6 review round, M5):
  # As the operator recolouring a built-in category while the built-in seed
  # backfills default colours,
  # I want my colour kept,
  # so that the backfill never overwrites a colour it read as unset before
  # I chose one.
  #
  # Acceptance criteria:
  # - The backfill decides on the category as stored under the write's lock:
  #   a colour set after the seed read the tree stays, and the backfill
  #   journals nothing for that category.
  test "the colour backfill never overwrites a colour chosen after it read the tree" do
    Classifications.ensure_builtins()
    asset = Classifications.list_trees() |> tree("asset_class")
    equity = category(asset, "equity")

    set_color = fn color ->
      Repo.query!("SELECT set_config('portfolixir.journal_actor', 'test', true)")

      Repo.update_all(
        from(c in Portfolixir.Classifications.Category, where: c.id == ^equity.id),
        set: [color: color]
      )
    end

    {:ok, _} = Repo.transaction(fn -> set_color.(nil) end)

    test_pid = self()
    handler = "colour-backfill-race-#{System.unique_integer([:positive])}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, %{query: query}, _config ->
          if self() == test_pid and query =~ ~r/FROM "classification_categories"/ and
               not (query =~ "FOR") and Process.get(:recoloured) == nil do
            Process.put(:recoloured, true)
            set_color.("#123abc")
          end
        end,
        nil
      )

    try do
      Classifications.ensure_builtins()
    after
      :telemetry.detach(handler)
    end

    assert Repo.get!(Portfolixir.Classifications.Category, equity.id).color == "#123abc"
  end

  test "recolors a built-in category without unlocking its structure" do
    Classifications.ensure_builtins()

    asset = Classifications.list_trees() |> tree("asset_class")
    equity = category(asset, "equity")

    assert {:ok, updated} =
             Classifications.recolor_category(Portfolixir.Actor.owner_ui(), equity, "#123abc")

    assert updated.color == "#123abc"

    # Re-seeding must not clobber the user-chosen color.
    Classifications.ensure_builtins()
    reloaded = Classifications.list_trees() |> tree("asset_class") |> category("equity")
    assert reloaded.color == "#123abc"

    # Names/keys stay locked.
    assert {:error, :builtin_locked} =
             Classifications.update_category(Portfolixir.Actor.owner_ui(), equity, %{
               name: "Stocks"
             })
  end

  test "stores an optional category description and blanks whitespace to nil" do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    cid = classification.id

    {:ok, with_desc} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: cid,
        name: "Core",
        description: "  Long-term holdings  "
      })

    assert with_desc.description == "Long-term holdings"

    {:ok, blank} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: cid,
        name: "Satellite",
        description: "   "
      })

    assert blank.description == nil
  end

  # User story:
  # As a maintainer fixing asset classes,
  # I want dragging a security in the built-in asset-class tree to set its class,
  # so that wrong or missing classes are correctable, like in Portfolio Performance.
  test "reclassifying in the asset-class tree edits the security's asset_class" do
    Classifications.ensure_builtins()

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
        name: "Opaque Holding XYZ",
        currency_code: "EUR"
      })

    trees = Classifications.list_trees()
    asset_class = Enum.find(trees, &(&1.classification.key == "asset_class"))
    etf = Enum.find(asset_class.categories, &(&1.key == "etf"))

    assert {:ok, 1} =
             Classifications.reclassify_securities(
               Portfolixir.Actor.owner_ui(),
               [security.id],
               etf.id
             )

    assert Catalog.get_security(security.id).asset_class == "etf"

    # The derived asset-class assignment now reflects the edit.
    refreshed =
      Classifications.list_trees()
      |> Enum.find(&(&1.classification.key == "asset_class"))

    assert %{security_id: security.id, category_id: etf.id} in refreshed.assignments

    # Dragging to "Unsorted" resets it to automatic (inferred on read).
    assert {:ok, 1} =
             Classifications.reset_asset_class(Portfolixir.Actor.owner_ui(), [security.id])

    assert Catalog.get_security(security.id).asset_class == nil

    # The currency tree is intrinsic and cannot be reassigned this way.
    currency = Enum.find(trees, &(&1.classification.key == "currency"))

    assert {:error, :not_reclassifiable} =
             Classifications.reclassify_securities(
               Portfolixir.Actor.owner_ui(),
               [security.id],
               hd(currency.categories).id
             )
  end

  # --- S35 L2 begin ---
  # User story (#1494, N-06 of the security review of 2026-11-11):
  # As the operator sorting securities in the built-in asset-class tree,
  # I want a move onto a group node ("Leverage products", "Investment
  # products") refused,
  # so that no security stores a group's key as its asset class, a value the
  # per-row writer refuses.
  #
  # Acceptance criteria:
  # - A move onto a group node answers {:error, :not_an_asset_class} and
  #   changes no security's stored class.
  # - A move onto one of the group's classes still lands.
  test "a move onto a group node of the asset-class tree is refused and stores nothing" do
    Classifications.ensure_builtins()

    security = security!(%{name: "Kestrel Turbo", asset_class: "equity"})
    asset = Classifications.list_trees() |> tree("asset_class")

    for group <- ["leverage_products", "investment_products"] do
      assert {:error, :not_an_asset_class} =
               Classifications.reclassify_securities(
                 Portfolixir.Actor.owner_ui(),
                 [security.id],
                 category(asset, group).id
               )

      assert Catalog.get_security(security.id).asset_class == "equity"
    end

    assert {:ok, 1} =
             Classifications.reclassify_securities(
               Portfolixir.Actor.owner_ui(),
               [security.id],
               category(asset, "knock_out").id
             )

    assert Catalog.get_security(security.id).asset_class == "knock_out"
  end

  # --- S35 L2 end ---

  test "seeds the certificate/leverage groups as a hierarchy" do
    Classifications.ensure_builtins()

    asset = Classifications.list_trees() |> tree("asset_class")

    leverage = category(asset, "leverage_products")
    investment = category(asset, "investment_products")

    assert leverage.parent_id == nil
    assert category(asset, "warrant").parent_id == leverage.id
    assert category(asset, "knock_out").parent_id == leverage.id
    assert category(asset, "factor_certificate").parent_id == leverage.id
    assert category(asset, "discount_certificate").parent_id == investment.id
    assert category(asset, "reverse_convertible").parent_id == investment.id

    # Re-seeding stays idempotent: no duplicate categories.
    Classifications.ensure_builtins()
    categories = Classifications.list_trees() |> tree("asset_class") |> Map.fetch!(:categories)
    assert Enum.count(categories, &(&1.key == "warrant")) == 1
  end

  # User story (#565):
  # As a local portfolio maintainer,
  # I want each classification tree to expose per-level column data,
  # so that the securities table can show the assigned category of any tree
  # and level as a configurable column, like Portfolio Performance does.
  #
  # Acceptance criteria:
  # - `column_specs/0` lists every classification with its level count.
  # - `security_level_names/3` maps each assigned security to the category
  #   name on the requested level (an ancestor for deeper assignments).
  # - A security assigned above the requested level has no entry.
  # - Works for custom trees and the built-in derived trees.
  test "exposes classification trees as per-level column data" do
    Classifications.ensure_builtins()

    {:ok, strategy} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, growth} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: strategy.id,
        name: "Growth"
      })

    {:ok, tech} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: strategy.id,
        name: "Tech",
        parent_id: growth.id
      })

    {:ok, stability} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: strategy.id,
        name: "Stability"
      })

    deep = security!(%{name: "Deep Corp", isin: "US0000000001"})
    shallow = security!(%{name: "Shallow Corp", isin: "US0000000002"})
    unassigned = security!(%{name: "Unsorted Corp", isin: "US0000000003"})
    warrantco = security!(%{name: "Warrant Co", isin: "US0000000004", asset_class: "warrant"})

    {:ok, _} =
      Classifications.assign_security(Portfolixir.Actor.owner_ui(), deep.id, strategy.id, tech.id)

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        shallow.id,
        strategy.id,
        stability.id
      )

    specs = Classifications.column_specs()
    by_key = Map.new(specs, fn spec -> {spec.classification.key, spec} end)

    assert Enum.find(specs, &(&1.classification.id == strategy.id)).levels == 2
    assert by_key["asset_class"].levels == 2
    assert by_key["currency"].levels == 1

    # Custom tree, level 1: the deep assignment resolves to its root ancestor.
    {:ok, level_one} = Classifications.security_level_names(strategy.id, 1)
    assert level_one[deep.id] == "Growth"
    assert level_one[shallow.id] == "Stability"
    refute Map.has_key?(level_one, unassigned.id)

    # Custom tree, level 2: only assignments that reach that depth appear.
    {:ok, level_two} = Classifications.security_level_names(strategy.id, 2)
    assert level_two[deep.id] == "Tech"
    refute Map.has_key?(level_two, shallow.id)

    # Built-in tree: derived assignments resolve levels the same way.
    asset_tree = by_key["asset_class"].classification
    {:ok, asset_one} = Classifications.security_level_names(asset_tree.id, 1)
    {:ok, asset_two} = Classifications.security_level_names(asset_tree.id, 2)
    assert asset_one[warrantco.id] == "Leverage products"
    assert asset_two[warrantco.id] == "Warrant"
    assert asset_one[deep.id] == "Equity"
    refute Map.has_key?(asset_two, deep.id)

    # Unknown classification ids are an explicit error, never a crash.
    assert Classifications.security_level_names(-1, 1) == {:error, :not_found}
  end

  test "infers certificate and leverage asset classes from the security name" do
    assert infer("HVB Turbo Long Examplia 40 O.End") == "knock_out"
    assert infer("Optionsschein Call auf OMW") == "warrant"
    assert infer("DZ BANK Faktor 4x Long") == "factor_certificate"
    assert infer("Aktienanleihe auf OMW AG") == "reverse_convertible"
    assert infer("Discount-Zertifikat auf VELMORA") == "discount_certificate"
    assert infer("HVB DiscC VELMORA 100") == "discount_certificate"
    assert infer("DiscP KALVO 40") == "discount_certificate"
    assert infer("Muster Bonus-Zertifikat Examplia") == "bonus_certificate"
    assert infer("Muster Express-Zertifikat Examplia") == "express_certificate"
    assert infer("SG Call 15000 Examplia 40") == "warrant"

    assert infer("BNP Paribas Em.-u.Handelsg.mbH TurboL 17.01.23 Examplia Crude 58") ==
             "knock_out"

    assert infer("Boerse Stuttgart Commodities EUWAX Gold II 2017(17/Und)") == "commodity"

    # Ordinary equities are never misread as certificates.
    refute infer("Northern Express Co.") == "express_certificate"
    assert infer("Arbolia Inc.") == "equity"
  end

  # User story:
  # As the operator steering by a tree of my own beside the built-in ones,
  # I want every screen that opens on one tree to open on mine,
  # so that a plan on it is never missed because the built-ins were there
  # first.
  #
  # Acceptance criteria:
  # - Each row: the trees in their order, and the default: the first of the
  #   operator's own, else the asset classes, else the first there is.
  # - Without a list, the stored trees are asked.
  test "the default tree is the first of the operator's own, else the asset classes" do
    built_in = &%Classification{built_in: true, key: &1, name: &1}
    own = &%Classification{built_in: false, name: &1}

    for {trees, default} <- [
          {[], nil},
          {[built_in.("currency"), built_in.("asset_class")], "asset_class"},
          {[built_in.("currency")], "currency"},
          {[built_in.("asset_class"), built_in.("currency"), own.("Strategy")], "Strategy"},
          {[built_in.("asset_class"), own.("Strategy"), own.("Regions")], "Strategy"}
        ] do
      chosen = Classifications.default_classification(trees)
      assert (chosen && chosen.name) == default
    end

    assert Classifications.default_classification() == nil
    :ok = Classifications.ensure_builtins()
    assert Classifications.default_classification().key == "asset_class"

    {:ok, stored} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    assert Classifications.default_classification().id == stored.id
  end
end
