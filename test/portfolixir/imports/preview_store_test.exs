defmodule Portfolixir.Imports.PreviewStoreTest do
  # async: false — all tests share the single named ETS table
  # (:Portfolixir.Imports.PreviewStore) started by the application supervisor.
  # Running concurrently would cause key collisions between tests.
  use ExUnit.Case, async: false

  alias Portfolixir.Imports.PreviewStore

  # A store that earlier tests filled evicts the oldest entry on the next one.
  setup do
    PreviewStore.clear()
    on_exit(&PreviewStore.clear/0)
  end

  defp token(label),
    do: "test-token-#{label}-#{System.unique_integer([:positive])}"

  # User story:
  # As a local portfolio maintainer who switches the UI locale mid-upload,
  # I want the parsed preview and mapping to survive the LiveView remount,
  # so that I do not have to re-upload the file after changing language.
  #
  # Acceptance criteria:
  # - What was parked last under a key comes back until it is deleted.
  # - The periodic sweep drops a preview untouched for more than two hours
  #   and keeps the others.
  describe "the parked preview" do
    test "comes back as parked last, and is gone once deleted" do
      key = token("round-trip")
      assert PreviewStore.get(key) == nil

      assert :ok = PreviewStore.put(key, %{entries: [1]}, %{choice: "create"})
      assert PreviewStore.get(key) == {%{entries: [1]}, %{choice: "create"}}

      assert :ok = PreviewStore.put(key, %{entries: [2]}, %{choice: "map"})
      assert PreviewStore.get(key) == {%{entries: [2]}, %{choice: "map"}}

      assert :ok = PreviewStore.delete(key)
      assert PreviewStore.get(key) == nil
    end

    test "is swept once untouched for more than two hours" do
      now = System.os_time(:second)
      [stale, kept] = [token("stale"), token("kept")]
      assert :ok = PreviewStore.put(stale, :preview, :mapping, touched_at: now - 7_201)
      # Ten minutes are left to it, however slow the machine.
      assert :ok = PreviewStore.put(kept, :preview, :mapping, touched_at: now - 6_600)
      assert PreviewStore.parked?(stale)

      send(PreviewStore, :sweep)
      # Answered after the sweep.
      :sys.get_state(PreviewStore)

      refute PreviewStore.parked?(stale)
      assert PreviewStore.parked?(kept)
    end
  end

  # User story (#768):
  # As an operator whose instance is reachable by more than one browser,
  # I want the preview store bounded and keyed by a derived value,
  # so that parked previews cannot grow without limit and the raw session
  # secret never sits in a public table.
  #
  # Acceptance criteria:
  # - put/3 with a nil or empty key stores nothing.
  # - The store keeps at most `max_entries/0` previews; the oldest-touched
  #   entry is evicted when a new one arrives.
  # - put_mapping/2 replaces only the mapping of an existing entry and is a
  #   no-op for an absent key.
  # - key_for/1 derives a fixed-length key that is not the token itself.
  describe "budget and keying" do
    test "refuses empty keys" do
      assert :ignored = PreviewStore.put(nil, :preview, :mapping)
      assert :ignored = PreviewStore.put("", :preview, :mapping)
      assert PreviewStore.get("") == nil
    end

    # User story (E25 S5, F41):
    # As the operator of a small instance,
    # I want parking a preview in a full store to cost the same whatever the
    # other previews hold,
    # so that one upload never copies every parked preview into its process.
    #
    # Acceptance criteria:
    # - Eviction selects only keys and timestamps: a put into a full store of
    #   large previews runs in a process whose heap could not hold one of
    #   them, and still evicts the oldest-touched key.
    test "eviction removes the oldest keys without reading any preview payload" do
      large = Enum.to_list(1..100_000)
      keys = for i <- 1..PreviewStore.max_entries(), do: token("heavy-#{i}")

      keys
      |> Enum.with_index()
      |> Enum.each(fn {key, index} ->
        :ok = PreviewStore.put(key, {:preview, index, large}, :mapping, touched_at: index)
      end)

      newcomer = token("newcomer")

      {pid, ref} =
        spawn_monitor(fn ->
          # A heap smaller than one parked preview.
          Process.flag(:max_heap_size, %{size: 150_000, kill: true, error_logger: false})
          :ok = PreviewStore.put(newcomer, :small, :mapping)
        end)

      assert_receive {:DOWN, ^ref, :process, ^pid, reason}, 5_000
      assert reason == :normal

      [oldest | rest] = keys
      assert PreviewStore.get(oldest) == nil
      assert PreviewStore.get(newcomer) == {:small, :mapping}
      assert Enum.all?(rest, &(PreviewStore.get(&1) != nil))
    end

    # User story (security review 2026-10-12, H07):
    # As the operator of an instance whose UI anyone on the host can reach,
    # I want the parked previews bounded by the bytes they hold,
    # so that the store's memory is fixed whatever the files parked in it.
    #
    # Acceptance criteria:
    # - The budget is 256 MiB unless the instance sets another.
    # - Past the byte budget the oldest-touched entries are evicted, and the
    #   newest entry is retrievable.
    # - A preview larger than one entry's share is not parked, and the entry
    #   its key held before is dropped, so a remount never shows an older file.
    test "evicts past the byte budget and refuses a preview past one entry's share" do
      assert PreviewStore.max_bytes() == 256 * 1024 * 1024

      Application.put_env(:portfolixir, :import_preview_max_bytes, 8 * 1024 * 1024)
      on_exit(fn -> Application.delete_env(:portfolixir, :import_preview_max_bytes) end)

      # About 1.6 MB each: five fit the budget, a sixth evicts the oldest.
      payload = fn index -> {:preview, index, Enum.to_list(1..100_000)} end
      keys = for i <- 1..6, do: token("bytes-#{i}")

      keys
      |> Enum.with_index()
      |> Enum.each(fn {key, index} ->
        assert :ok = PreviewStore.put(key, payload.(index), :mapping, touched_at: index)
      end)

      [oldest | rest] = keys
      assert PreviewStore.get(oldest) == nil
      assert Enum.all?(rest, &(PreviewStore.get(&1) != nil))

      held = :ets.info(PreviewStore, :memory) * :erlang.system_info(:wordsize)
      assert held <= PreviewStore.max_bytes()

      # Past a quarter of the budget: refused, and the key's older file goes.
      [kept | _] = rest
      assert :too_large = PreviewStore.put(kept, Enum.to_list(1..200_000), :mapping)
      assert PreviewStore.get(kept) == nil
      refute PreviewStore.parked?(kept)
    end

    # User story (security review 2026-10-12, H08):
    # As the operator who reloads the Imports page with a preview parked,
    # I want what the page shows of it parked beside it,
    # so that a remount shows it without computing it again.
    #
    # Acceptance criteria:
    # - put/4 with a summary parks it; restore/1 answers it with the preview
    #   and the mapping; get/1 still answers the preview and the mapping.
    # - put_summary/2 replaces only the summary; summary/1 reads it alone;
    #   both ignore an absent key.
    test "parks a summary beside the preview and replaces only it" do
      key = token("summary")
      assert :ok = PreviewStore.put(key, :preview, :mapping, summary: %{counts: 1})
      assert {:preview, :mapping, %{counts: 1}} = PreviewStore.restore(key)
      assert {:preview, :mapping} = PreviewStore.get(key)

      assert :ok = PreviewStore.put_summary(key, %{counts: 2})
      assert PreviewStore.summary(key) == %{counts: 2}
      assert {:preview, :mapping, %{counts: 2}} = PreviewStore.restore(key)

      assert :ignored = PreviewStore.put_summary(token("absent"), %{})
      assert PreviewStore.summary(token("absent")) == nil
      assert PreviewStore.restore(nil) == nil
    end

    test "put_mapping/2 replaces only the mapping" do
      key = token("mapping")
      assert :ok = PreviewStore.put(key, :preview, :m1)
      assert :ok = PreviewStore.put_mapping(key, :m2)
      assert {:preview, :m2} = PreviewStore.get(key)

      assert :ignored = PreviewStore.put_mapping(token("absent"), :m3)
      assert :ignored = PreviewStore.put_mapping(nil, :m3)
      assert :ok = PreviewStore.delete(nil)
      assert :ok = PreviewStore.delete(token("absent"))
    end

    test "key_for/1 derives a fixed-length key that is not the token" do
      key = PreviewStore.key_for("csrf-secret")
      assert key != "csrf-secret"
      assert String.length(key) == 64
      assert key == PreviewStore.key_for("csrf-secret")
      assert PreviewStore.key_for(nil) == nil
      assert PreviewStore.key_for("") == nil
    end
  end
end
