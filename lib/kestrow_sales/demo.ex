defmodule KestrowSales.Demo do
  @moduledoc """
  The Sales design's demonstration of 25 November 2026, as the steps that make it: the quotes its
  pipeline shows at 08:40, KQ-0129 to KQ-0152 without the security quotes, which are field
  service's own orders, and the people it names. Every company, person and figure is made up.

  One story, told two ways: `KestrowSales.Seed` issues each step as the seed's actor, stamped at
  its time in the story moved to the present, and `mix kestrow_sales.load_demo` sends it to `/api`
  of an installation as the person each step names, stamped when it is sent. So both give the
  same quotes, the same references and the same figures.

  A step is a map: its `key`; `at`, its time in the story; `as`, the role that takes it
  (`:estimator`, `:engineer`, `:administrator`, or `:reading_assistant` for a reading, which
  `/api` makes itself); and either `command`, a command's name and its params as `/api` takes
  them, or `read`, the key of the step that received the inquiry read. The quotes are received
  in reference order, so the reference sequence gives each its design's number, though the
  design's times are not always in that order (KQ-0145 and KQ-0146; KQ-0147 to KQ-0149).
  """

  @typedoc "One step of the story."
  @type step :: %{
          required(:key) => String.t(),
          required(:at) => DateTime.t(),
          required(:as) => :estimator | :engineer | :administrator | :reading_assistant,
          optional(:command) => {String.t(), map()},
          optional(:read) => String.t()
        }

  # The story's present: the pipeline as the design shows it.
  @now ~U[2026-11-25 08:40:00Z]

  # Ruth Ellison, the estimator, and Tom Hadley, the engineer: made-up ids, the ones a developer
  # signs in as (`/dev/sign-in`) to be them.
  @ruth_ellison "5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0001"
  @tom_hadley "5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0002"

  @holme_moss "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0129"
  # Field service's own id of KO-0091, under which its demonstration's data takes the order.
  @holme_moss_order "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000091"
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

  @doc "The story's present, 08:40 on Wednesday 25 November 2026, when the pipeline is as shown."
  @spec now() :: DateTime.t()
  def now, do: @now

  @doc "The people the design names, by id: who the steps of each role are."
  @spec people() :: %{String.t() => String.t()}
  def people, do: %{@ruth_ellison => "Ruth Ellison", @tom_hadley => "Tom Hadley"}

  @doc "Every step, in the order it is taken."
  @spec steps() :: [step()]
  def steps do
    named() ++
      holme_moss() ++
      kelham() ++
      sefton() ++
      wharfedale() ++
      brightside() ++
      castlegate() ++
      ironbridge() ++
      marlowe() ++
      calder_vale() ++ brindley() ++ ashcombe() ++ wolds() ++ trentside() ++ pennine()
  end

  defp named do
    for {key, id} <- [{"ruth-ellison", @ruth_ellison}, {"tom-hadley", @tom_hadley}] do
      %{
        key: "person-" <> key,
        at: ~U[2026-10-26 08:00:00Z],
        as: :administrator,
        command: {"name_person", %{"person_id" => id, "full_name" => people()[id]}}
      }
    end
  end

  # Handed over as KO-0091 on 12 November: field service gave the number when it took the order.
  defp holme_moss do
    inquiry("kq-0129", @holme_moss, ~U[2026-10-30 09:12:00Z], "Holme Moss Developments", """
    Hello,

    Please quote 24 FD30 single-leaf doorsets for Thornbury Lane Care Home, Bradford BD3, \
    926 x 2040, no glass, lever handles. We would like them fitted 30 November–4 December.

    Kind regards,
    Rob Ellis
    Project Manager, Holme Moss Developments
    """) ++
      [
        site("kq-0129", @holme_moss, ~U[2026-11-02 09:40:00Z],
          address: "Thornbury Lane Care Home, Bradford",
          postcode: "BD3",
          requested: {"2026-11-30", "2026-12-04"}
        ),
        estimate("kq-0129", @holme_moss, ~U[2026-11-02 09:50:00Z],
          from: "2026-11-30",
          to: "2026-12-04",
          limited_by: "parts",
          installers: 5
        ),
        sent("kq-0129", @holme_moss, ~U[2026-11-02 10:05:00Z]),
        step("kq-0129-accepted", ~U[2026-11-12 14:20:00Z], "record_customer_acceptance", %{
          "quote_id" => @holme_moss,
          "order_id" => @holme_moss_order
        }),
        step("kq-0129-handed-over", ~U[2026-11-12 14:21:00Z], "record_handover", %{
          "quote_id" => @holme_moss,
          "order_id" => @holme_moss_order,
          "order_reference" => "KO-0091"
        })
      ]
  end

  # 2,200 wide, non-standard for an FD60 double leaf: an engineer approved it.
  defp kelham do
    inquiry("kq-0136", @kelham, ~U[2026-11-09 10:02:00Z], "Kelham Island Lofts", """
    Hi,

    Could you quote 9 FD60 double-leaf doorsets, 2200 wide, standard height, with fire-rated \
    vision panels and panic bars, for Kelham Island Lofts, Alma Street, Sheffield S3?

    Regards,
    Martin Doyle
    Project Manager, Kelham Island Lofts
    """) ++
      [
        %{
          key: "kq-0136-approved",
          at: ~U[2026-11-10 11:30:00Z],
          as: :engineer,
          command:
            {"approve_line",
             %{
               "quote_id" => @kelham,
               "line_id" => "line-1",
               "note" =>
                 "2200 is inside the tested range for the FD60 double with the certified closer."
             }}
        },
        site("kq-0136", @kelham, ~U[2026-11-12 14:00:00Z],
          address: "Kelham Island Lofts, Alma Street, Sheffield",
          postcode: "S3",
          requested: {"2027-01-11", "2027-01-22"}
        ),
        estimate("kq-0136", @kelham, ~U[2026-11-12 14:10:00Z],
          from: "2027-01-11",
          to: "2027-01-15",
          limited_by: "parts",
          installers: 3
        ),
        sent("kq-0136", @kelham, ~U[2026-11-12 15:00:00Z])
      ]
  end

  # The fire rating was not in it: an estimator gave it.
  defp sefton do
    inquiry("kq-0138", @sefton, ~U[2026-11-12 09:30:00Z], "Sefton Care Homes", """
    Hello,

    We need 5 fire doors with glass panels for Seaforth Lodge Care Home, Liverpool L21: single \
    leaf, 926 wide, lever handles. Early December if you can.

    Thanks,
    Claire Moss
    Estates Lead, Sefton Care Homes
    """) ++
      [
        corrected("kq-0138", @sefton, ~U[2026-11-12 10:15:00Z], fire_rating: "FD30"),
        site("kq-0138", @sefton, ~U[2026-11-13 10:30:00Z],
          address: "Seaforth Lodge Care Home, Liverpool",
          postcode: "L21",
          requested: {"2026-12-07", "2026-12-18"}
        ),
        estimate("kq-0138", @sefton, ~U[2026-11-13 10:40:00Z],
          from: "2026-12-07",
          to: "2026-12-08",
          limited_by: "parts",
          installers: 4
        ),
        sent("kq-0138", @sefton, ~U[2026-11-13 11:00:00Z])
      ]
  end

  defp wharfedale do
    inquiry(
      "kq-0140",
      @wharfedale,
      ~U[2026-11-16 14:10:00Z],
      "Wharfedale Schools Partnership",
      """
      Good afternoon,

      Please quote 15 FD30 single-leaf doorsets for Otley Road Primary, Leeds LS16, 926 x 2040, \
      no glass, lever handles. Fitting 14–18 December.

      Kind regards,
      Helen Marsh
      Business Manager, Wharfedale Schools Partnership
      """
    ) ++
      [
        site("kq-0140", @wharfedale, ~U[2026-11-17 09:20:00Z],
          address: "Otley Road Primary, Leeds",
          postcode: "LS16",
          requested: {"2026-12-14", "2026-12-18"}
        ),
        estimate("kq-0140", @wharfedale, ~U[2026-11-17 09:30:00Z],
          from: "2026-12-14",
          to: "2026-12-16",
          limited_by: "parts",
          installers: 4
        ),
        sent("kq-0140", @wharfedale, ~U[2026-11-17 09:45:00Z])
      ]
  end

  # The width was not in it: an estimator gave it.
  defp brightside do
    inquiry("kq-0142", @brightside, ~U[2026-11-20 15:30:00Z], "Brightside Regeneration Ltd", """
    Hi,

    Can you quote 8 FD30 single-leaf doors for Sheaf Street Lofts, Sheffield S1? No glass, \
    lever handles. We would like them in 14–18 December.

    Thanks,
    Owen Price
    Development Manager, Brightside Regeneration Ltd
    """) ++
      [
        corrected("kq-0142", @brightside, ~U[2026-11-23 09:00:00Z], width_mm: "926"),
        site("kq-0142", @brightside, ~U[2026-11-23 09:30:00Z],
          address: "Sheaf Street Lofts, Sheffield",
          postcode: "S1",
          requested: {"2026-12-14", "2026-12-18"}
        ),
        estimate("kq-0142", @brightside, ~U[2026-11-23 09:40:00Z],
          from: "2026-12-17",
          to: "2026-12-18",
          limited_by: "crew",
          installers: 2
        ),
        sent("kq-0142", @brightside, ~U[2026-11-23 10:30:00Z])
      ]
  end

  # Standard glass in a fire door: incompatible, and nobody answered within four hours.
  defp castlegate do
    inquiry("kq-0144", @castlegate, ~U[2026-11-24 11:40:00Z], "Castlegate Retail Park", """
    Please quote 20 FD30 single doors for the Coppergate units, 926 x 2040, each with a standard \
    glass vision panel and lever handles. Fitting wanted 11–22 January.

    Mark Fenton
    Facilities Manager
    """) ++
      [
        site("kq-0144", @castlegate, ~U[2026-11-24 12:05:00Z],
          address: "Coppergate units, Castlegate Retail Park, York",
          postcode: "YO1",
          requested: {"2027-01-11", "2027-01-22"}
        )
      ]
  end

  # Priced without a person; its site and dates are not confirmed.
  defp ironbridge do
    inquiry(
      "kq-0145",
      @ironbridge,
      ~U[2026-11-25 07:18:00Z],
      "Ironbridge Logistics",
      """
      Hello,

      Please quote 4 FD30 double-leaf doorsets, 1800 x 2040, with fire-rated vision panels and \
      panic bars, for our Stafford Park distribution hub, Telford TF3. Any time in the first \
      half of December.

      Regards,
      Neil Barker
      Facilities Manager, Ironbridge Logistics
      """,
      read_at: ~U[2026-11-25 07:19:00Z]
    )
  end

  # The customer was asked what the inquiry left out.
  defp marlowe do
    inquiry("kq-0146", @marlowe, ~U[2026-11-24 13:20:00Z], "Marlowe Street Medical Centre", """
    Hello,

    We are refitting our treatment rooms and need 8 new fire doors with vision panels. Could you \
    send us a price? Early in the new year would suit us.

    Many thanks,
    Alison Kerr
    Practice Manager
    """) ++
      [
        step("kq-0146-asked", ~U[2026-11-24 15:10:00Z], "request_information", %{
          "quote_id" => @marlowe,
          "questions" => [
            "What fire rating do the doors need: none, FD30 or FD60?",
            "Are the doors single-leaf or double-leaf?",
            "How wide is each doorset, in millimetres?"
          ]
        })
      ]
  end

  # The demonstration's own quote: priced without a person, its site confirmed, not yet sent.
  defp calder_vale do
    inquiry("kq-0147", @calder_vale, ~U[2026-11-25 08:31:00Z], "Calder Vale Construction Ltd", """
    Hi Kestrow team,

    We’re the main contractor on the Kirkgate Student Residence, Leeds LS2. Could you quote for \
    12 FD60 double-leaf doorsets, 1800 x 2100, with fire-rated vision panels and panic bars on \
    all of them?

    We’d need them installed between 11 and 29 January 2027.

    Thanks,
    Joanne Pryce
    Package Manager, Calder Vale Construction Ltd
    """) ++
      [
        site("kq-0147", @calder_vale, ~U[2026-11-25 08:36:00Z],
          address: "Kirkgate Student Residence, Leeds",
          postcode: "LS2",
          requested: {"2027-01-11", "2027-01-29"}
        )
      ]
  end

  # Vague: with an estimator, five reasons to settle.
  defp brindley do
    inquiry(
      "kq-0148",
      @brindley,
      ~U[2026-11-25 06:50:00Z],
      "Brindley & Hart Builders",
      """
      Morning, can you price about 10 fire doors for the Sneinton Library job? Standard size, \
      some with glass. Need them fitted in Feb if poss.
      Cheers, Dean\
      """,
      channel: "whatsapp"
    )
  end

  # 1,150 wide, non-standard for an FD60 single leaf: with an engineer.
  defp ashcombe do
    inquiry(
      "kq-0149",
      @ashcombe,
      ~U[2026-11-25 06:13:00Z],
      "Ashcombe Homes",
      "Please quote 6 x FD60 single doorsets at 1150 wide for the accessible flats on the " <>
        "ground floor. Lever handles, no glass.",
      read_at: ~U[2026-11-25 06:14:00Z]
    ) ++
      [
        site("kq-0149", @ashcombe, ~U[2026-11-25 07:55:00Z],
          address: "Ecclesall Road apartments, Sheffield",
          postcode: "S11",
          requested: {"2027-02-01", "2027-02-12"}
        )
      ]
  end

  defp wolds do
    inquiry(
      "kq-0150",
      @wolds,
      ~U[2026-11-25 08:39:00Z],
      "Wolds Living Ltd",
      """
      Good morning,

      Please could you quote 14 FD30 single-leaf doorsets for the flat entrances at Prince \
      Street Court, Hull HU2, 926 x 2040, with lever handles and no glass.

      We would like them fitted 1–12 February 2027.

      Kind regards,
      Simon Carr
      Procurement, Wolds Living Ltd
      """,
      read_at: ~U[2026-11-25 08:40:00Z]
    )
  end

  defp trentside do
    inquiry("kq-0151", @trentside, ~U[2026-11-25 08:09:00Z], "Trentside Schools Trust", """
    Hello,

    We need 16 new FD30 classroom doors at Derby Road Academy, Derby DE1: single leaf, 926 wide, \
    standard height, each with a fire-rated vision panel and lever handles.

    Could they go in over February half term, 15–19 February?

    Thanks,
    Nadia Brooks
    Estates Manager, Trentside Schools Trust
    """)
  end

  # Leaves and width are not in it: with an estimator.
  defp pennine do
    inquiry(
      "kq-0152",
      @pennine,
      ~U[2026-11-25 08:40:00Z],
      "Pennine Hotels Group",
      """
      Hi, can you price 6 FD30 fire doors for the second floor corridor at the Station Hotel, \
      Harrogate HG1? Closers on all of them and lever handles. Before Easter ideally.
      Gary Lund, Pennine Hotels\
      """,
      channel: "whatsapp"
    )
  end

  defp inquiry(key, id, at, customer, text, options \\ []) do
    [
      step(key <> "-received", at, "receive_inquiry", %{
        "quote_id" => id,
        "channel" => Keyword.get(options, :channel, "email"),
        "customer_name" => customer,
        "raw_text" => String.trim_trailing(text)
      }),
      %{
        key: key <> "-read",
        at: Keyword.get(options, :read_at, at),
        as: :reading_assistant,
        read: key <> "-received"
      }
    ]
  end

  defp site(key, id, at, site) do
    {from, to} = site[:requested]

    step(key <> "-site", at, "confirm_site_details", %{
      "quote_id" => id,
      "site_address" => site[:address],
      "postcode" => site[:postcode],
      "requested_from" => from,
      "requested_to" => to
    })
  end

  defp estimate(key, id, at, estimate) do
    step(key <> "-estimate", at, "record_installation_estimate", %{
      "quote_id" => id,
      "earliest_start" => estimate[:from],
      "estimated_end" => estimate[:to],
      "limited_by" => estimate[:limited_by],
      "qualified_installers" => estimate[:installers]
    })
  end

  defp sent(key, id, at), do: step(key <> "-sent", at, "send_quote", %{"quote_id" => id})

  defp corrected(key, id, at, values) do
    corrections =
      for {attribute, value} <- values,
          do: %{"attribute" => Atom.to_string(attribute), "value" => value}

    step(key <> "-corrected", at, "correct_line", %{
      "quote_id" => id,
      "line_id" => "line-1",
      "corrections" => corrections
    })
  end

  defp step(key, at, name, params),
    do: %{key: key, at: at, as: :estimator, command: {name, params}}
end
