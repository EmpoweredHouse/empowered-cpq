defmodule KestrowSales.Seed do
  @moduledoc """
  Fills the application with sample data to try it on, in an ephemeral environment of EHOS only,
  never in production (`needs.database.seed` in `ehos.yaml`, eh-os D-98).

  EHOS runs `run/0` after the migration, from the application's image, as the schema's owner,
  with nothing of the application running: `/app/bin/kestrow_sales eval "KestrowSales.Seed.run()"`.
  It starts `KestrowSales.Repo` and an Oban that runs no queue, and runs `priv/repo/seeds.exs`,
  which `mix ecto.setup` runs on a development database too.

  - **A business fact**, an event a contract declares, is recorded through the contract's
    command: `add/2` issues each step of a profile as the system actor `:sample_data`, which the
    command's `by:` names. `/ehos-app:sample-data` drafts the steps and keeps them in step with
    every change to a contract.
  - **`small` is the Sales design's demonstration** (`KestrowSales.Demo`): each step's params
    read as `/api` reads them (`EhosContract.Form`), and each event stamped at its time in the
    story, moved so that the story's 08:40 is when the seed runs (`KestrowSales.Clock`).
  - **A row the application owns itself** is written by the script, with an upsert or
    `on_conflict: :nothing`, never into the engine's tables.
  - **It runs at every start of the workload**, so each step is keyed `sample:<step>` and a
    second run replays it, and the script adds what it adds once; both quickly, since each start
    waits for them.
  - **It ships in every image**, production's included, so it holds no real data, credentials
    or secrets, and refuses the environments `:production_environments` names; `run/0` also
    refuses where `EHOS_ENVIRONMENT` names none, as EHOS always names one.
  - **`EHOS_SEED_PROFILE` chooses what `add/2` adds**: `empty`, or `small`, the default.
  """

  alias EhosContract.{Actor, Form, Receipt, Rejection}
  alias KestrowSales.Contracts.Quoting
  alias KestrowSales.Contracts.Quoting.Events.InquiryRead
  alias KestrowSales.{Clock, Demo, InquiryReaderImpl}
  alias KestrowSales.Quoting.ReadInquiry

  @app :kestrow_sales
  @profiles ["empty", "small"]

  # The commands a person may issue that no profile issues, with why: for example
  # `AddCustomer => "its event holds a personal field, which the seed cannot seal yet"`
  # (ehos-tools#646).
  @not_seeded %{
    Quoting.Commands.RejectLine =>
      "the demonstration's pipeline, the Sales design's, holds no line an engineer rejected",
    Quoting.Commands.RecordCustomerDecline =>
      "the demonstration's pipeline, the Sales design's, holds no declined quote"
  }

  # Refusals that mean a step's fact is already there, under a key of its own: the seed done.
  @already []

  @doc "Runs the seed as EHOS does, with the application's configuration (`run/1`)."
  @spec run() :: :ok
  def run do
    Application.load(@app)
    run(config())
  end

  @doc """
  Runs `priv/repo/seeds.exs` with `KestrowSales.Repo` started, and Oban, which runs nothing
  here; both stop before it returns. Raises, before starting either, where `:environment` names no
  environment or one of `:production_environments`. `config` decides these refusals alone: the
  script's `add/2` reads the application's.
  """
  @spec run(keyword()) :: :ok
  def run(config) do
    named!(config[:environment])
    refuse_production!(config)
    script = Application.app_dir(@app, "priv/repo/seeds.exs")

    # Isolated: nothing here listens for a notification, so it holds no connection of its own.
    oban =
      @app
      |> Application.fetch_env!(Oban)
      |> Keyword.merge(
        queues: false,
        plugins: false,
        peer: false,
        notifier: Oban.Notifiers.Isolated
      )

    {:ok, _result, _apps} =
      Ecto.Migrator.with_repo(KestrowSales.Repo, fn _repo ->
        {:ok, _started} = Application.ensure_all_started(:oban)
        {:ok, pid} = Oban.start_link(oban)

        # Stopped before `with_repo` stops the repo, which its processes query.
        try do
          if File.exists?(script), do: Code.eval_file(script)
        after
          Supervisor.stop(pid)
        end
      end)

    :ok
  end

  @doc "The profile `EHOS_SEED_PROFILE` names, `small` when it names none."
  @spec profile() :: String.t()
  def profile, do: known(config()[:profile])

  @doc "The profiles the seed knows."
  @spec profiles() :: [String.t()]
  def profiles, do: @profiles

  @doc """
  Issues the profile's steps in order, and answers each step's key, its command and whether it
  was `:added` now or there `:already`. Raises where `:environment` is one of
  `:production_environments`, whatever calls it, on an unknown profile, and on a step refused for
  any reason but its fact being there already.
  """
  @spec add(String.t(), keyword()) :: [{String.t(), module(), :added | :already}]
  def add(profile, config \\ config()) do
    refuse_production!(config)
    EhosContract.Registry.load!()

    shift = DateTime.diff(Clock.current().now(), Demo.now(), :microsecond)
    {added, _receipts} = Enum.map_reduce(steps(known(profile)), %{}, &step(&1, &2, shift))
    added
  end

  @doc "The commands a person may issue that the seed leaves out on purpose."
  @spec not_seeded() :: [module()]
  def not_seeded, do: Map.keys(@not_seeded)

  defp steps("empty"), do: []
  defp steps("small"), do: Demo.steps()

  # Each step at its time in the story, moved by `shift`, so its events are stamped then.
  defp step(step, receipts, shift) do
    at = DateTime.add(step.at, shift, :microsecond)
    {module, outcome, receipt} = EhosContract.Clock.at(at, fn -> issue(step, receipts) end)
    {{step.key, module, outcome}, Map.put(receipts, step.key, receipt)}
  end

  # A reading, as the quote's effect `read_inquiry` makes it once a queue runs, under its key, by
  # phrases: the story's readings are the design's, and the seed, run at every start, calls no
  # language model.
  defp issue(%{key: key, read: received}, receipts) do
    [event | _] = Map.fetch!(receipts, received).events
    {outcome, receipt} = event |> ReadInquiry.read(InquiryReaderImpl) |> outcome(key)
    {InquiryRead, outcome, receipt}
  end

  defp issue(%{key: key, command: {name, params}}, _receipts) do
    command = command!(key, name, params)

    {outcome, receipt} =
      Quoting
      |> EhosContract.dispatch(command,
        actor: Actor.system(:sample_data),
        idempotency_key: "sample:#{key}",
        supply: true
      )
      |> outcome(key)

    {command.__struct__, outcome, receipt}
  end

  # The params read as `/api` reads them; a step they do not make a command names the fields,
  # never their values.
  defp command!(key, name, params) do
    case Form.to_struct(Form.changeset({:command, "kestrow-sales.#{name}"}, params)) do
      {:ok, command} ->
        command

      {:error, changeset} ->
        raise "the sample step #{key} is no #{name}: #{inspect(Keyword.keys(changeset.errors))}"
    end
  end

  defp outcome({:ok, %Receipt{duplicate: false} = receipt}, _key), do: {:added, receipt}
  defp outcome({:ok, %Receipt{duplicate: true} = receipt}, _key), do: {:already, receipt}

  # Not `in`, which the compiler reads as always false while `@already` is empty.
  defp outcome({:error, %Rejection{invariant: invariant}}, key),
    do: refused(Enum.member?(@already, invariant), invariant, key)

  # An error by its kind alone: its detail can hold the command's values, which a log never does.
  defp outcome({:error, {kind, _detail}}, key) when is_atom(kind),
    do: raise("the sample step #{key} failed: #{kind}")

  defp outcome({:error, kind}, key) when is_atom(kind),
    do: raise("the sample step #{key} failed: #{kind}")

  defp outcome({:error, _reason}, key),
    do: raise("the sample step #{key} failed, for a reason this seed does not name")

  defp refused(true, _invariant, _key), do: {:already, nil}

  defp refused(false, invariant, key),
    do: raise("the sample step #{key} was refused #{invariant}")

  defp known(nil), do: "small"
  defp known(""), do: "small"
  defp known(profile) when profile in @profiles, do: profile

  defp known(profile),
    do: raise("no sample profile #{profile}: the seed knows #{Enum.join(@profiles, ", ")}")

  defp config, do: Application.fetch_env!(@app, __MODULE__)

  # EHOS names the environment it runs the seed in: one with no name was run some other way, and
  # could be pointed at any database.
  defp named!(environment) when environment in [nil, ""],
    do: raise("EHOS_ENVIRONMENT names no environment, so the seed does not run")

  defp named!(_environment), do: :ok

  defp refuse_production!(config),
    do: production!(config[:environment] in Keyword.fetch!(config, :production_environments))

  defp production!(false), do: :ok

  defp production!(true),
    do: raise("sample data is an ephemeral environment's, never production's")
end
