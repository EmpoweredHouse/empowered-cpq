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
  alias KestrowSales.Domain.Values.Correction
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

  # The Sales design's demonstration (25 November 2026), every customer, contact and site made
  # up: the quotes its pipeline shows at 08:40, KQ-0129 to KQ-0152 without the security quotes,
  # which are field service's own orders. Received in reference order, so the reference sequence
  # (first number 129) gives each its design's number; the numbers the design skips are quotes
  # the customer declined. Each quote's id is a made-up UUID, the same at every start.
  @holme_moss "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0129"
  @holme_moss_order "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c9091"
  @kelham "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0136"
  @sefton "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0138"
  @wharfedale "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0140"
  @brightside "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0142"
  @castlegate "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0144"
  @ironbridge "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0145"
  @marlowe "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0146"
  @calder_vale "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0147"
  @brindley "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0148"
  @ashcombe "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0149"
  @wolds "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0150"
  @trentside "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0151"
  @pennine "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0152"

  # The quotes whose numbers the design skips: each priced, sent and declined.
  @declined [
    {130, "Aire Street Properties Ltd", 6, "Went with the landlord's own joiner"},
    {131, "Barrowfield Homes Ltd", 10, "Project postponed to the spring"},
    {132, "Colne Bridge Lettings", 4, "Chose a cheaper supplier"},
    {133, "Dearnside Housing Co-operative", 12, "Funding not approved"},
    {134, "Elmfield Court Management", 8, "Went with another supplier"},
    {135, "Fernhill Sports Club", 3, "Doors kept for another year"},
    {137, "Greystone Business Centre", 16, "Chose a cheaper supplier"},
    {139, "Hollins Mill Apartments", 20, "Went with the main contractor's supplier"},
    {141, "Ingleby Fold Lettings", 5, "Project cancelled"},
    {143, "Kirkby Lane Surgery", 7, "Went with another supplier"}
  ]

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
    holme_moss() ++
      declined(130..135) ++
      kelham() ++
      declined([137]) ++
      sefton() ++
      declined([139]) ++
      wharfedale() ++
      declined([141]) ++
      brightside() ++
      declined([143]) ++
      castlegate() ++
      ironbridge() ++ marlowe() ++ calder_vale() ++ brindley() ++ ashcombe() ++ open_today()
  end

  # Handed over as KO-0091 in the design; the seed records the acceptance, and leaves the
  # handover to a person's call to field service (`@not_seeded`). Its inquiry left out the width.
  defp holme_moss do
    inquiry(
      "kq-0129",
      @holme_moss,
      "Holme Moss Developments",
      "Please quote 24 FD30 single leaf doorsets, no glass, lever handles, for the Thornbury " <>
        "Lane care home at our Bradford site, fitted between 30 November and 4 December 2026. " <>
        "Regards, Rob Ellis"
    ) ++
      [
        asked("kq-0129", @holme_moss, ["How wide is each doorset, in millimetres?"]),
        answered("kq-0129", @holme_moss, width_mm: "926"),
        site("kq-0129", @holme_moss, "Thornbury Lane Care Home, Thornbury Lane, Bradford", "BD3",
          from: ~D[2026-11-30],
          to: ~D[2026-12-04]
        ),
        estimate("kq-0129", @holme_moss, ~D[2026-11-30], ~D[2026-12-04], :crew, 4),
        sent("kq-0129", @holme_moss),
        {"kq-0129-accepted", Quoting,
         %RecordCustomerAcceptance{quote_id: @holme_moss, order_id: @holme_moss_order}}
      ]
  end

  # Sent, awaiting an answer. The design has KQ-0136 2,200 wide, which an engineer must approve,
  # and the seed never approves (`@not_seeded`): at 2,000 it is standard, at the same price.
  defp kelham do
    inquiry(
      "kq-0136",
      @kelham,
      "Kelham Island Lofts",
      "Please quote 9 FD60 double-leaf doorsets, 2000 wide, with vision panels and panic bars, " <>
        "for Kelham Island Lofts at our Sheffield site. Thanks, Martin Doyle"
    ) ++
      sold("kq-0136", @kelham, "Kelham Island Lofts, Alma Street, Sheffield", "S3",
        requested: {~D[2027-01-04], ~D[2027-01-15]},
        estimate: {~D[2027-01-11], ~D[2027-01-15], :parts, 3}
      )
  end

  defp sefton do
    inquiry(
      "kq-0138",
      @sefton,
      "Sefton Care Homes",
      "Could you quote 5 FD30 single leaf doorsets, 926 wide, with vision panels, for the " <>
        "Southport home? Many thanks, Claire Moss"
    ) ++
      sold("kq-0138", @sefton, "Sefton Lodge Care Home, Lord Street, Southport", "PR8",
        requested: {~D[2026-12-07], ~D[2026-12-11]},
        estimate: {~D[2026-12-09], ~D[2026-12-09], :crew, 4}
      )
  end

  # Becomes KO-0094 at 11:10 on the day, handed over by a person.
  defp wharfedale do
    inquiry(
      "kq-0140",
      @wharfedale,
      "Wharfedale Schools Partnership",
      "Please quote 15 FD30 single leaf doorsets, 926 wide, no glass, for Otley Road Primary, " <>
        "fitted between 14 and 18 December 2026. Kind regards, Helen Marsh"
    ) ++
      sold("kq-0140", @wharfedale, "Otley Road Primary School, Otley Road, Leeds", "LS16",
        requested: {~D[2026-12-14], ~D[2026-12-18]},
        estimate: {~D[2026-12-14], ~D[2026-12-16], :parts, 3}
      )
  end

  # Becomes KO-0095 at 13:50 on the day; field service fits it on Thursday 17 December.
  defp brightside do
    inquiry(
      "kq-0142",
      @brightside,
      "Brightside Regeneration Ltd",
      "Please quote 8 FD30 single leaf doorsets, 926 x 2040, no glass, lever handles, for " <>
        "Sheaf Street Lofts, fitted between 14 and 18 December 2026. Regards, Owen Price"
    ) ++
      sold("kq-0142", @brightside, "Sheaf Street Lofts, Sheaf Street, Sheffield", "S1",
        requested: {~D[2026-12-14], ~D[2026-12-18]},
        estimate: {~D[2026-12-17], ~D[2026-12-18], :crew, 3}
      )
  end

  # Standard glass in a fire door: incompatible, with an estimator.
  defp castlegate do
    inquiry(
      "kq-0144",
      @castlegate,
      "Castlegate Retail Park",
      "We need 20 FD30 single leaf doorsets, 926 wide, with standard glass, for the Castlegate " <>
        "retail units. Thanks, Mark Fenton"
    )
  end

  # Priced without a person; its site not confirmed yet.
  defp ironbridge do
    inquiry(
      "kq-0145",
      @ironbridge,
      "Ironbridge Logistics",
      "Please quote 4 FD30 double-leaf doorsets, 1800 wide, with fire-rated glass and panic " <>
        "bars, for the Ironbridge warehouse. Regards, Neil Barker"
    )
  end

  # The customer was asked what the line is missing.
  defp marlowe do
    inquiry(
      "kq-0146",
      @marlowe,
      "Marlowe Street Medical Centre",
      "Could you price 8 fire doors for the new consulting rooms? Kind regards, Alison Kerr"
    ) ++
      [
        asked("kq-0146", @marlowe, [
          "What fire rating do the doors need: none, FD30 or FD60?",
          "Are the doors single-leaf or double-leaf?",
          "How wide is each doorset, in millimetres?"
        ])
      ]
  end

  # The demonstration's own: priced without a person, its site confirmed; the estimate, the
  # sending and the acceptance happen on the day.
  defp calder_vale do
    inquiry(
      "kq-0147",
      @calder_vale,
      "Calder Vale Construction Ltd",
      "We need 12 FD60 double-leaf doorsets, 1800 wide, with vision panels and panic bars, for " <>
        "the Kirkgate student residence, site in Leeds, installed between 11 and 29 January " <>
        "2027. Kind regards, Joanne Pryce"
    ) ++
      [
        site("kq-0147", @calder_vale, "Kirkgate Student Residence, Kirkgate, Leeds", "LS2",
          from: ~D[2027-01-11],
          to: ~D[2027-01-29]
        )
      ]
  end

  # Vague, by WhatsApp: with an estimator.
  defp brindley do
    inquiry(
      "kq-0148",
      @brindley,
      "Brindley & Hart Builders",
      "Hi, can you price about 10 fire doors, standard size, some with glass? Cheers, Dean Whitlow",
      :whatsapp
    )
  end

  # Non-standard only: with an engineer, who approves it on the day.
  defp ashcombe do
    inquiry(
      "kq-0149",
      @ashcombe,
      "Ashcombe Homes",
      "Please quote 6 FD60 single leaf doorsets, 1150 x 2040, for the plant rooms at our " <>
        "Wetherby site."
    )
  end

  # The morning's last inquiries. The design has KQ-0151's reader unavailable and the form
  # filled by hand; no command makes the reader unavailable, so the reader reads it here.
  defp open_today do
    inquiry(
      "kq-0150",
      @wolds,
      "Wolds Living Ltd",
      "Please quote 14 FD30 single leaf doorsets, 926 wide, no glass. Thanks, Simon Carr"
    ) ++
      inquiry(
        "kq-0151",
        @trentside,
        "Trentside Schools Trust",
        "Please quote 16 FD30 single leaf doorsets, 926 wide, with fire-rated glass. " <>
          "Regards, Nadia Brooks"
      ) ++
      inquiry(
        "kq-0152",
        @pennine,
        "Pennine Hotels Group",
        "Hi, 6 FD30 doors for the hotel refurb please. Thanks, Gary Lund",
        :whatsapp
      )
  end

  defp declined(numbers) do
    for {number, customer, quantity, note} <- @declined,
        number in numbers,
        step <- declined_story(number, customer, quantity, note),
        do: step
  end

  defp declined_story(number, customer, quantity, note) do
    key = "kq-0#{number}"
    id = "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0#{number}"

    inquiry(
      key,
      id,
      customer,
      "Please quote #{quantity} FD30 single leaf doorsets, 926 wide, no glass."
    ) ++
      sold(key, id, "#{customer}, Leeds", "LS1",
        requested: {~D[2026-12-07], ~D[2026-12-11]},
        estimate: {~D[2026-12-07], ~D[2026-12-08], :parts, 4}
      ) ++
      [{key <> "-declined", Quoting, %RecordCustomerDecline{quote_id: id, note: note}}]
  end

  defp inquiry(key, id, customer, text, channel \\ :email) do
    [
      {key <> "-received", Quoting,
       %ReceiveInquiry{
         quote_id: id,
         channel: channel,
         customer_name: customer,
         raw_text: text,
         reference: nil
       }},
      {key <> "-read", :read, key <> "-received"}
    ]
  end

  # A priced quote's site, its installation estimate, and the quote sent.
  defp sold(key, id, address, postcode, dates) do
    {from, to} = dates[:requested]
    {start, finish, limited_by, installers} = dates[:estimate]

    [
      site(key, id, address, postcode, from: from, to: to),
      estimate(key, id, start, finish, limited_by, installers),
      sent(key, id)
    ]
  end

  defp site(key, id, address, postcode, requested) do
    {key <> "-site", Quoting,
     %ConfirmSiteDetails{
       quote_id: id,
       site_address: address,
       postcode: postcode,
       requested_from: requested[:from],
       requested_to: requested[:to]
     }}
  end

  defp estimate(key, id, start, finish, limited_by, installers) do
    {key <> "-estimate", Quoting,
     %RecordInstallationEstimate{
       quote_id: id,
       earliest_start: start,
       estimated_end: finish,
       limited_by: limited_by,
       qualified_installers: installers
     }}
  end

  defp sent(key, id), do: {key <> "-sent", Quoting, %SendQuote{quote_id: id}}

  defp asked(key, id, questions),
    do: {key <> "-asked", Quoting, %RequestInformation{quote_id: id, questions: questions}}

  defp answered(key, id, values) do
    corrections =
      for {attribute, value} <- values,
          do: %Correction{attribute: Atom.to_string(attribute), value: value}

    {key <> "-answered", Quoting,
     %CorrectLine{quote_id: id, line_id: "line-1", corrections: corrections}}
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
