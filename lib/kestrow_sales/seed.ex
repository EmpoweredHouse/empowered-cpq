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

  alias EhOsContract.{Actor, Receipt, Rejection}
  alias KestrowSales.Contracts.Quoting
  alias KestrowSales.Contracts.Quoting.Events.InquiryRead
  alias KestrowSales.Quoting.ReadInquiry

  alias KestrowSales.Contracts.Quoting.Commands.{
    ConfirmSiteDetails,
    CorrectLine,
    RecordCustomerAcceptance,
    RecordCustomerDecline,
    RecordInstallationEstimate,
    ReceiveInquiry,
    RequestInformation,
    SendQuote
  }

  @app :kestrow_sales
  @profiles ["empty", "small"]

  # The commands a person may issue that no profile issues, with why: for example
  # `AddCustomer => "its event holds a personal field, which the seed cannot seal yet"`
  # (ehos-tools#646).
  @not_seeded %{
    Quoting.Commands.ApproveLine =>
      "an engineer's approval is a person's authority, which the application's own code never holds",
    Quoting.Commands.RejectLine =>
      "an engineer's rejection is a person's authority, which the application's own code never holds",
    Quoting.Commands.RecordHandover =>
      "a handover is recorded only once field service took the order, which only a person's call to it does"
  }

  # Five made-up customers and their inquiries, none of them anyone's. The first three are the
  # inquiries the demonstration reads: priced without a person, sent to an estimator, sent to an
  # engineer. The last two are further along, so every screen has something to show.
  @leeds "3f6c1a2e-0a4b-4c8e-9a51-1d2e3f4a5b01"
  @schools "8d21c0f4-6b3a-4e17-a2c9-5e0b7d4f1a02"
  @plant_room "b47e9a16-2c58-4d0f-9e13-7a6c2b8d0f03"
  @changing_rooms "51c9e3a7-8f02-4b6d-b7e4-0d3a9c1e5b04"
  @offices "e0a4f7b2-3d91-4c5e-8a06-9b2f1c7d4e05"
  @changing_rooms_order "9a7d2c40-5e1b-4f3a-8c6d-2b1e0f9a8c04"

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
    EhOsContract.Registry.load!()

    {added, _receipts} = Enum.map_reduce(steps(known(profile)), %{}, &step/2)
    added
  end

  @doc "The commands a person may issue that the seed leaves out on purpose."
  @spec not_seeded() :: [module()]
  def not_seeded, do: Map.keys(@not_seeded)

  # A step is `{key, contract, command}`. Its command is a struct, or a function of the receipts
  # of the steps before it, keyed by step, for an identity the engine generated:
  # `fn %{"company" => r} -> ... end`. A step `{key, :read, received}` reads the inquiry the step
  # `received` appended, as the quote's effect `read_inquiry` does once a queue runs.
  defp steps("empty"), do: []

  defp steps("small") do
    [
      {"leeds-received", Quoting,
       %ReceiveInquiry{
         reference: nil,
         quote_id: @leeds,
         channel: :email,
         customer_name: "Harrowgate Construction Ltd",
         raw_text:
           "Hello, we need 12 FD60 double-leaf doorsets, 1800 wide, with vision panels and " <>
             "panic bars, site in Leeds, needed by the end of January. Thanks, Dan"
       }},
      {"leeds-read", :read, "leeds-received"},
      {"leeds-site", Quoting,
       %ConfirmSiteDetails{
         quote_id: @leeds,
         site_address: "Kirkstall Works, Unit 4, Leeds",
         postcode: "LS4 2QB",
         requested_from: ~D[2027-01-11],
         requested_to: ~D[2027-01-29]
       }},
      {"schools-received", Quoting,
       %ReceiveInquiry{
         reference: nil,
         quote_id: @schools,
         channel: :whatsapp,
         customer_name: "Calder Valley Schools Trust",
         raw_text: "Hi, can you price about 10 fire doors, standard size, some with glass? Ta"
       }},
      {"schools-read", :read, "schools-received"},
      {"plant-room-received", Quoting,
       %ReceiveInquiry{
         reference: nil,
         quote_id: @plant_room,
         channel: :email,
         customer_name: "Don Valley Engineering Ltd",
         raw_text:
           "Could you quote for an FD60 single leaf doorset, 1150 wide, for the plant room " <>
             "at our Sheffield site? Regards, Priya"
       }},
      {"plant-room-read", :read, "plant-room-received"},
      {"changing-rooms-received", Quoting,
       %ReceiveInquiry{
         reference: nil,
         quote_id: @changing_rooms,
         channel: :email,
         customer_name: "Pennine Leisure Ltd",
         raw_text:
           "Please quote 8 FD30 single leaf doorsets, 926 x 2040, with vision panels and " <>
             "lever handles, for the changing rooms at our Halifax site."
       }},
      {"changing-rooms-read", :read, "changing-rooms-received"},
      {"changing-rooms-site", Quoting,
       %ConfirmSiteDetails{
         quote_id: @changing_rooms,
         site_address: "Pennine Leisure Centre, Hall Lane, Halifax",
         postcode: "HX1 2QF",
         requested_from: ~D[2027-02-01],
         requested_to: ~D[2027-02-19]
       }},
      {"changing-rooms-estimate", Quoting,
       %RecordInstallationEstimate{
         quote_id: @changing_rooms,
         earliest_start: ~D[2027-02-01],
         estimated_end: ~D[2027-02-03],
         limited_by: :crew,
         qualified_installers: 4
       }},
      {"changing-rooms-sent", Quoting, %SendQuote{quote_id: @changing_rooms}},
      {"changing-rooms-accepted", Quoting,
       %RecordCustomerAcceptance{quote_id: @changing_rooms, order_id: @changing_rooms_order}},
      {"offices-received", Quoting,
       %ReceiveInquiry{
         reference: nil,
         quote_id: @offices,
         channel: :email,
         customer_name: "Aire Street Properties Ltd",
         raw_text: "Hi, could you price 6 internal doorsets for our new offices, maybe double?"
       }},
      {"offices-read", :read, "offices-received"},
      {"offices-asked", Quoting,
       %RequestInformation{
         quote_id: @offices,
         questions: [
           "What fire rating do the doors need: none, FD30 or FD60?",
           "Are the doors single-leaf or double-leaf?",
           "How wide is each doorset, in millimetres?"
         ]
       }},
      {"offices-answered", Quoting,
       %CorrectLine{
         quote_id: @offices,
         line_id: "line-1",
         corrections: [
           %KestrowSales.Domain.Values.Correction{attribute: "fire_rating", value: "none"},
           %KestrowSales.Domain.Values.Correction{attribute: "leaves", value: "double"},
           %KestrowSales.Domain.Values.Correction{attribute: "width_mm", value: "1600"}
         ]
       }},
      {"offices-site", Quoting,
       %ConfirmSiteDetails{
         quote_id: @offices,
         site_address: "14 Aire Street, Leeds",
         postcode: "LS1 4PR",
         requested_from: ~D[2027-03-01],
         requested_to: ~D[2027-03-12]
       }},
      {"offices-estimate", Quoting,
       %RecordInstallationEstimate{
         quote_id: @offices,
         earliest_start: ~D[2027-03-01],
         estimated_end: ~D[2027-03-02],
         limited_by: :crew,
         qualified_installers: 4
       }},
      {"offices-sent", Quoting, %SendQuote{quote_id: @offices}},
      {"offices-declined", Quoting,
       %RecordCustomerDecline{quote_id: @offices, note: "Went with the landlord's own joiner"}}
    ]
  end

  defp step({key, :read, received}, receipts) do
    [event | _] = Map.fetch!(receipts, received).events
    {outcome, receipt} = event |> ReadInquiry.read() |> outcome(key)
    {{key, InquiryRead, outcome}, Map.put(receipts, key, receipt)}
  end

  defp step({key, contract, build}, receipts) do
    command = command(build, receipts)

    {outcome, receipt} =
      contract
      |> EhOsContract.dispatch(command,
        actor: Actor.system(:sample_data),
        idempotency_key: "sample:#{key}",
        supply: true
      )
      |> outcome(key)

    {{key, command.__struct__, outcome}, Map.put(receipts, key, receipt)}
  end

  defp command(build, receipts) when is_function(build, 1), do: build.(receipts)
  defp command(command, _receipts), do: command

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
