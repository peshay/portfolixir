defmodule Portfolixir.SettingsTest do
  # group: :settings -- the keys are the instance's: one row each, which a
  # sandboxed test holds until it ends (see view_scope_test.exs).
  use Portfolixir.DataCase, async: true, group: :settings

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Settings

  # User story:
  # As a local portfolio maintainer whose portfolios were migrated to views,
  # I want the one-time migration notice to stay dismissed once I close it,
  # so that my daily check-in is not nagged by a notice I already read.
  #
  # Acceptance criteria:
  # - The notice starts undismissed; dismissing persists server-side, twice
  #   as well as once.
  # - A reset announces the next migration again.
  test "the migration notice stays dismissed until it is reset" do
    refute Settings.migration_notice_dismissed?()

    :ok = Settings.dismiss_migration_notice()
    :ok = Settings.dismiss_migration_notice()
    assert Settings.migration_notice_dismissed?()

    :ok = Settings.reset_migration_notice()
    refute Settings.migration_notice_dismissed?()
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to mark one view as my default,
  # so that the Wealth page and dashboard open on the slice of wealth I steer.
  #
  # Acceptance criteria:
  # - With no preference set the default is nil (the built-in "Everything").
  # - Setting a view id persists it; setting nil clears back to Everything.
  # - A default that no longer names a live view reads as nil (graceful).
  test "default view preference round-trips and degrades gracefully" do
    assert Settings.default_view_id() == nil

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Mine #{System.unique_integer([:positive])}"})

    :ok = Settings.set_default_view(Actor.owner_ui(), view.id)
    assert Settings.default_view_id() == view.id

    :ok = Settings.set_default_view(Actor.owner_ui(), nil)
    assert Settings.default_view_id() == nil

    :ok = Settings.set_default_view(Actor.owner_ui(), view.id)
    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)
    assert Settings.default_view_id() == nil
  end
end
