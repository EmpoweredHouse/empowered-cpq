defmodule KestrowSales.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use KestrowSales.DataCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  setup {KestrowSales.Mocks, :setup_mocks}

  using do
    quote do
      alias KestrowSales.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import KestrowSales.DataCase
      import KestrowSales.Factories
    end
  end

  setup tags do
    KestrowSales.DataCase.setup_sandbox(tags)
    :ok
  end

  @doc """
  Sets up the sandbox based on the test tags.
  """
  def setup_sandbox(tags) do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(KestrowSales.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  @doc """
  Runs what is waiting, as `EhosContract.Testing.drain/1` does with `opts`, at the time
  `KestrowSales.Clock` gives: the one the test fixed, or the real one. A timer job decides it is
  due by `EhosContract.Clock.now/0`, so a drain outside `EhosContract.Clock.at/2` would fire a
  timer by the real time, and a story fixed in the past would move on as the days pass.
  """
  @spec drain(keyword()) :: EhosContract.Testing.drained()
  def drain(opts \\ []) do
    EhosContract.Clock.at(KestrowSales.Clock.current().now(), fn ->
      EhosContract.Testing.drain(opts)
    end)
  end

  @doc """
  A helper that transforms changeset errors into a map of messages.

      assert {:error, changeset} = Accounts.create_user(%{password: "short"})
      assert "password is too short" in errors_on(changeset).password
      assert %{password: ["password is too short"]} = errors_on(changeset)

  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
