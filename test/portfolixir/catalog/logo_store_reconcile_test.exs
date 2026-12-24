defmodule Portfolixir.Catalog.LogoStoreReconcileTest do
  # What the store does about logo files gone from the disk, and its run when
  # the application starts. Swaps the configured logo directory and the boot
  # gate: not async.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog
  import Portfolixir.LogoFixtures, only: [logo_dir!: 0, png: 0]
  import Portfolixir.StubPlug, only: [recorded: 1, send_as: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Journal

  setup do
    %{dir: logo_dir!()}
  end

  # User story (#933, redesigned in review pass 1):
  # As an operator whose instance lost logo files — an upgrade across F59's
  # move into the volume, a lost, unmounted or restored volume —
  # I want a stored logo whose file is gone marked rather than cleared,
  # so that the row shows its monogram or flag and counts as without a logo,
  # while nothing about the logo is destroyed: the path, the source and the
  # lock stay, a remounted or restored volume heals the mark at the next run,
  # and no holding is reclassified.
  #
  # Acceptance criteria:
  # - A path that names no regular file gets logo_file_missing: true; path,
  #   source and lock are kept, whatever the lock. has_logo reads false and
  #   file_missing true. The effective asset class does not move.
  # - An existing empty directory marks every row, retired and benchmark
  #   securities included.
  # - Every write is journaled under the system job "logo_reconcile" and
  #   broadcast.
  # - A present file of every stored extension (png, jpg, webp) is never
  #   marked; the "no logo" choice is never touched; nothing is journaled for
  #   them.
  # - A mark is removed when the file is back; a second run writes, journals
  #   and broadcasts nothing.
  # - The write is a compare-and-set inside the locked row: a path that moved
  #   or a file state that changed since the check writes nothing.
  # - Storing a logo (discovered, chosen or uploaded) and removing one clear
  #   the mark.
  # - One info line names the counts when anything changed.
  describe "reconcile_missing_files/1" do
    test "marks every logo whose file is gone and keeps everything else", %{dir: dir} do
      found = with_logo!(security!("Arbolia Inc."), "wikipedia")
      chosen = with_logo!(security!("Brindle AG"), "manual", true)
      retired = with_logo!(security!("Corvala AG", %{is_retired: true}), "wikipedia")
      index = with_logo!(security!("Dunmere Index", %{is_benchmark: true}), "coingecko")

      # A company by its logo's source alone: a cleared source would move it.
      unclassified =
        with_logo!(security!("Zentavo", %{isin: "DEEXMPL20530", asset_class: nil}), "wikipedia")

      assert Security.effective_asset_class(unclassified) == "equity"
      rows = [found, chosen, retired, index, unclassified]
      :ok = LogoStore.subscribe()

      assert LogoStore.reconcile_missing_files(storage_dir: dir) == counts(marked: 5)

      for %{id: id, name: name} = row <- rows do
        marked = reload(row)
        assert marked.attributes == Map.put(row.attributes, "logo_file_missing", true), name

        assert {name, Catalog.logo_status(marked)} ==
                 {name,
                  %{
                    path: "/security_logos/#{id}.png",
                    source: row.attributes["logo_source"],
                    has_logo: false,
                    locked: row == chosen,
                    file_missing: true
                  }}

        assert {name, Security.effective_asset_class(marked)} ==
                 {name, Security.effective_asset_class(row)}

        assert {name, reconcile_writes(row)} == {name, [:update]}
        assert_received {:security_logo_updated, ^id}
      end
    end

    test "never marks a present file of any stored extension, nor the no-logo choice",
         %{dir: dir} do
      jpeg = <<0xFF, 0xD8, 0xFF, 0xE0, 0, 16>>
      webp = "RIFF" <> <<0, 0, 0, 0>> <> "WEBPVP8 "

      stored =
        for {name, bytes, type} <- [
              {"Arbolia Inc.", png(), "image/png"},
              {"Brindle AG", jpeg, "image/jpeg"},
              {"Corvala AG", webp, "image/webp"}
            ] do
          upload!(security!(name), bytes, type, dir)
        end

      assert Enum.map(stored, &Path.extname(&1.attributes["logo_path"])) == ~w(.png .jpg .webp)

      {:ok, no_logo} =
        LogoStore.remove_logo(Actor.owner_ui(), security!("Dunmere AG"), storage_dir: dir)

      before = Enum.map([no_logo | stored], &{&1.attributes, journal(&1)})
      :ok = LogoStore.subscribe()

      assert LogoStore.reconcile_missing_files(storage_dir: dir) == counts([])
      assert Enum.map([no_logo | stored], &{reload(&1).attributes, journal(&1)}) == before
      refute_received {:security_logo_updated, _id}
    end

    test "removes the mark once the file is back, and a second run does nothing", %{dir: dir} do
      gone = with_logo!(security!("Arbolia Inc."), "wikipedia")
      %{id: id} = back = with_logo!(security!("Brindle AG"), "manual", true)

      assert LogoStore.reconcile_missing_files(storage_dir: dir) == counts(marked: 2)
      after_first = {reload(gone), reload(back), journal(gone), journal(back)}
      :ok = LogoStore.subscribe()

      assert LogoStore.reconcile_missing_files(storage_dir: dir) == counts([])
      assert {reload(gone), reload(back), journal(gone), journal(back)} == after_first
      refute_received {:security_logo_updated, _id}

      File.write!(Path.join(dir, "#{id}.png"), png())

      assert LogoStore.reconcile_missing_files(storage_dir: dir) == counts(unmarked: 1)
      assert reload(back).attributes == back.attributes
      assert Catalog.logo_status(reload(back)).has_logo
      assert reconcile_writes(back) == [:update, :update]
      assert_received {:security_logo_updated, ^id}
      refute_received {:security_logo_updated, _other}
    end

    test "the mark is a compare-and-set inside the locked row" do
      found = with_logo!(security!("Arbolia Inc."), "wikipedia")
      path = found.attributes["logo_path"]

      # The path moved since the check: nothing is written.
      assert Catalog.put_logo_file_mark(found, "/security_logos/0.png", fn -> false end) ==
               {:error, :changed}

      # The file came back between the check and the write: nothing is written.
      assert Catalog.put_logo_file_mark(found, path, fn -> true end) == {:error, :changed}

      assert reload(found).attributes == found.attributes
      assert reconcile_writes(found) == []

      assert {:ok, marked} = Catalog.put_logo_file_mark(found, path, fn -> false end)
      assert marked.attributes["logo_file_missing"] == true
      assert reconcile_writes(found) == [:update]
    end

    test "storing or removing a logo clears the mark", %{dir: dir} do
      owner = Actor.owner_ui()
      url = "https://example.test/logo.png"
      opts = [req: recorded(&send_as(&1, "image/png", png())), storage_dir: dir]

      for {way, locked?, store, has_logo?} <- [
            {"an upload", true,
             &LogoStore.store_manual_bytes(owner, &1, png(), "image/png", storage_dir: dir),
             true},
            {"an override", true, &LogoStore.store_manual_override(owner, &1, url, opts), true},
            # A discovery replaces only an unlocked logo (the closing act).
            {"a discovery", false, &LogoStore.download_and_store(&1, url, :wikipedia, opts),
             true},
            {"a removal", true, &LogoStore.remove_logo(owner, &1, storage_dir: dir), false}
          ] do
        security = with_logo!(security!("Marked by #{way}"), "manual", locked?)
        path = security.attributes["logo_path"]
        {:ok, marked} = Catalog.put_logo_file_mark(security, path, fn -> false end)
        assert Catalog.logo_status(marked).file_missing, way

        assert {way, elem(store.(marked), 0)} == {way, :ok}
        refute Map.has_key?(reload(security).attributes, "logo_file_missing"), way
        assert {way, Catalog.logo_status(reload(security)).has_logo} == {way, has_logo?}
      end
    end

    test "logs one info line with the counts when it changes anything", %{dir: dir} do
      log_info!()
      with_logo!(security!("Arbolia Inc."), "wikipedia")
      with_logo!(security!("Brindle AG"), "manual", true)
      run = fn -> LogoStore.reconcile_missing_files(storage_dir: dir) end

      assert [line] = lines(capture_log([level: :info], run))
      assert line =~ "2 marked"
      assert line =~ "0 unmarked"
      assert line =~ "0 failed"

      assert capture_log([level: :info], run) == ""
    end
  end

  # User story (#933, review pass 2):
  # As an operator reading the log of an instance whose logo directory is in
  # an unusual state,
  # I want the reconciliation to stay quiet when there is nothing to check,
  # to stop rather than mark everything when it cannot look inside the
  # directory, to pass over a stored path that is not a string, and to name
  # a write it could not make,
  # so that a warning means something, and no mark is set on a guess.
  #
  # Acceptance criteria:
  # - No security stores a logo path: {:ok, all zero}, no warning, even when
  #   the directory does not exist yet.
  # - A directory that is missing, is none, or is readable but not searchable
  #   (its "." answers :eacces) skips the run with a warning naming it;
  #   nothing is written.
  # - A file that answers :eacces after that (a link into a directory the
  #   app may not search) stops the run there with a warning naming what was
  #   written before it; those writes stand.
  # - A stored logo_path that is not a string is passed over, not crashed on.
  # - A write that fails for another reason than :changed (the row has gone)
  #   is logged with the security's id and counted as failed, in the result
  #   and the info line.
  describe "reconcile_missing_files/1 on a directory or a row in an odd state" do
    test "is quiet when no security stores a logo path", %{dir: dir} do
      run = fn -> LogoStore.reconcile_missing_files(storage_dir: Path.join(dir, "not-yet")) end
      assert with_log(run) == {counts([]), ""}
    end

    test "a directory it cannot look into skips the run with a warning", %{dir: dir} do
      found = with_logo!(security!("Arbolia Inc."), "wikipedia")
      a_file = Path.join(dir, "a-file")
      File.write!(a_file, "")

      for {path, opts, reason} <- [
            {Path.join(dir, "missing"), [], :enoent},
            {a_file, [], :enotdir},
            {dir, [stat: fn _path -> {:error, :eacces} end], :eacces}
          ] do
        {result, log} =
          with_log(fn -> LogoStore.reconcile_missing_files([storage_dir: path] ++ opts) end)

        assert result == {:skipped, reason}
        assert log =~ "skipped (#933): the logo directory #{path} is missing or unreadable"
      end

      assert reload(found).attributes == found.attributes
      assert reconcile_writes(found) == []
    end

    test "a file it may not check stops the run partway and names what it wrote", %{dir: dir} do
      first = with_logo!(security!("Arbolia Inc."), "wikipedia")
      second = with_logo!(security!("Brindle AG"), "wikipedia")

      stat = fn path ->
        if Path.basename(path) == "#{second.id}.png",
          do: {:error, :eacces},
          else: File.stat(path)
      end

      {result, log} =
        with_log(fn -> LogoStore.reconcile_missing_files(storage_dir: dir, stat: stat) end)

      assert result == {:stopped, :eacces, %{marked: 1, unmarked: 0, failed: 0}}
      assert log =~ "stopped partway"
      assert log =~ "1 marked as file missing"
      refute log =~ "no logo was marked"
      assert Catalog.logo_status(reload(first)).file_missing
      refute Catalog.logo_status(reload(second)).file_missing
    end

    test "passes over a stored logo path that is not a string", %{dir: dir} do
      {:ok, odd} =
        Catalog.put_logo_attributes(security!("Arbolia Inc."), %{"logo_path" => 42})

      assert LogoStore.reconcile_missing_files(storage_dir: dir) == counts([])
      assert reload(odd).attributes == odd.attributes
    end

    test "logs a write it could not make with the security's id and counts it as failed",
         %{dir: dir} do
      log_info!()
      gone = with_logo!(security!("Arbolia Inc."), "wikipedia")
      kept = with_logo!(security!("Brindle AG"), "wikipedia")

      # The row goes away between the check and the write.
      stat = fn path ->
        if Path.basename(path) == "#{gone.id}.png" and Repo.get(Security, gone.id),
          do: {:ok, _} = Catalog.delete_security(Actor.owner_ui(), gone)

        File.stat(path)
      end

      {result, log} =
        with_log([level: :info], fn ->
          LogoStore.reconcile_missing_files(storage_dir: dir, stat: stat)
        end)

      assert result == counts(marked: 1, failed: 1)
      assert log =~ "##{gone.id}"
      assert log =~ ":not_found"
      assert log =~ "1 marked"
      assert log =~ "1 failed"
      assert Catalog.logo_status(reload(kept)).file_missing
    end
  end

  # User story (#933, review pass 1):
  # As an operator starting an instance,
  # I want the logo reconciliation to run after the supervisor is up, in a
  # supervised task of its own, against the configured logo directory,
  # so that it can neither hold up nor stop the boot, and its errors land in
  # the log.
  #
  # Acceptance criteria:
  # - Application.after_start/0, the step start/2 runs once the supervisor is
  #   up, starts it when :reconcile_logos_on_boot is on (off in config/test.exs)
  #   and returns :ok at once.
  # - It reads the configured directory: a file present there is not marked,
  #   a missing one is.
  # - A crash in the work is logged and the boot step still answers.
  # - A task that cannot start, with no supervisor or one that refuses it, is
  #   logged, and the boot step answers {:error, reason} rather than raising.
  describe "the reconciliation at boot" do
    setup %{dir: dir} do
      gate = Application.fetch_env!(:portfolixir, :reconcile_logos_on_boot)
      previous = Application.get_env(:portfolixir, LogoStore, [])
      Application.put_env(:portfolixir, LogoStore, Keyword.put(previous, :storage_dir, dir))
      Application.put_env(:portfolixir, :reconcile_logos_on_boot, true)

      on_exit(fn ->
        Application.put_env(:portfolixir, :reconcile_logos_on_boot, gate)
        Application.put_env(:portfolixir, LogoStore, previous)
      end)

      %{gate: gate}
    end

    test "after_start/0 starts it against the configured directory when the gate is on",
         %{dir: dir, gate: gate} do
      # The file of one sits in the configured directory, the other's nowhere.
      present = upload!(security!("Arbolia Inc."), png(), "image/png", dir)
      missing = with_logo!(security!("Brindle AG"), "wikipedia")

      # The test configuration switches it off, so no other test starts it.
      assert gate == false
      Application.put_env(:portfolixir, :reconcile_logos_on_boot, gate)
      boot!()
      refute Catalog.logo_status(reload(missing)).file_missing

      Application.put_env(:portfolixir, :reconcile_logos_on_boot, true)
      boot!()
      refute Catalog.logo_status(reload(present)).file_missing
      assert Catalog.logo_status(reload(missing)).file_missing
    end

    test "a crash in the work is logged and the boot step still answers" do
      log =
        capture_log(fn ->
          assert {:ok, pid} = Catalog.reconcile_logos_on_boot(fn -> raise "synthetic failure" end)
          await_exit(pid)
        end)

      assert log =~ "logo reconciliation"
      assert log =~ "synthetic failure"
      # Review pass 2: the crash keeps its stacktrace.
      assert log =~ "RuntimeError"
      assert log =~ ~r/test\/portfolixir\/catalog\/logo_store_reconcile_test\.exs:\d+/
    end

    test "a task that cannot start is logged and the boot step answers its reason" do
      full = start_supervised!({Task.Supervisor, max_children: 0})

      for {supervisor, named} <- [{:no_such_logo_supervisor, ":noproc"}, {full, ":max_children"}] do
        {result, log} =
          with_log(fn -> Catalog.reconcile_logos_on_boot(fn -> :ok end, supervisor) end)

        assert {:error, reason} = result
        assert inspect(reason) =~ named
        assert log =~ "The logo reconciliation (#933) could not start: #{inspect(reason)}"
      end
    end
  end

  # after_start/0 also logs the exposure warnings, which depend on how the
  # test endpoint is bound; they are not this file's subject.
  defp boot! do
    capture_log(fn ->
      assert Portfolixir.Application.after_start() == :ok
      Portfolixir.LogoSupervisor |> Task.Supervisor.children() |> Enum.each(&await_exit/1)
    end)
  end

  defp await_exit(pid) do
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _reason}, 5_000
  end

  defp log_info! do
    Logger.put_module_level(LogoStore, :info)
    on_exit(fn -> Logger.delete_module_level(LogoStore) end)
  end

  defp lines(log), do: log |> String.split("\n") |> Enum.filter(&(&1 =~ "#933"))

  defp counts(changed),
    do: {:ok, Enum.into(changed, %{marked: 0, unmarked: 0, failed: 0})}

  defp security!(name, attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{name: name, currency_code: "EUR", provider: "manual"}, attrs)
      )

    security
  end

  # The bookkeeping of a stored logo, without a file.
  defp with_logo!(security, source, locked? \\ false) do
    attrs = %{"logo_path" => "/security_logos/#{security.id}.png", "logo_source" => source}
    attrs = if locked?, do: Map.put(attrs, "logo_locked", true), else: attrs
    {:ok, updated} = Catalog.put_logo_attributes(security, attrs)
    updated
  end

  defp upload!(security, bytes, type, dir) do
    {:ok, updated} =
      LogoStore.store_manual_bytes(Actor.owner_ui(), security, bytes, type, storage_dir: dir)

    updated
  end

  # The operations journaled under the reconciliation's own system job.
  defp reconcile_writes(security) do
    for %{actor_type: :system_job, actor_label: "logo_reconcile"} = entry <- journal(security),
        do: entry.operation
  end

  defp journal(security),
    do: Journal.list_entries(resource_type: "security", resource_id: to_string(security.id))

  defp reload(security), do: Repo.get!(Security, security.id)
end
