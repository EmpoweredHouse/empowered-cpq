defmodule KestrowSales.SeedTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSales.DataCase, async: false

  alias EhOsContract.{Actor, Model, Registry}
  alias KestrowSales.Contracts.Quoting

  alias KestrowSales.Seed

  @production [environment: "production", production_environments: ["production"]]
  @in_production "sample data is an ephemeral environment's, never production's"
  @unnamed "EHOS_ENVIRONMENT names no environment, so the seed does not run"

  describe "add/2" do
    test "adds the small profile's facts to a database with none, each step once" do
      added = Seed.add("small")
      keys = Enum.map(added, &elem(&1, 0))

      assert {Enum.uniq(Enum.map(added, &elem(&1, 2))), Enum.uniq(keys)} == {[:added], keys}
    end

    # The Sales design's pipeline at 08:40 on 25 November: references, customers, stages and
    # amounts, from the catalogue. KQ-0129 is handed over there, by a person's call to field
    # service, which the seed leaves out; the numbers between are quotes the customer declined.
    test "reproduces the design's pipeline, without the security quotes" do
      Seed.add("small")
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())

      shown =
        for quote <- Enum.sort_by(quotes, & &1.reference), quote.status != :declined do
          {quote.reference, quote.customer_name, quote.status, quote.total}
        end

      assert shown == [
               {"KQ-0129", "Holme Moss Developments", :accepted, 1_819_656},
               {"KQ-0136", "Kelham Island Lofts", :sent, 2_306_304},
               {"KQ-0138", "Sefton Care Homes", :sent, 503_255},
               {"KQ-0140", "Wharfedale Schools Partnership", :sent, 1_137_285},
               {"KQ-0142", "Brightside Regeneration Ltd", :sent, 606_552},
               {"KQ-0144", "Castlegate Retail Park", :in_review, nil},
               {"KQ-0145", "Ironbridge Logistics", :priced, 908_460},
               {"KQ-0146", "Marlowe Street Medical Centre", :in_review, nil},
               {"KQ-0147", "Calder Vale Construction Ltd", :priced, 3_075_072},
               {"KQ-0148", "Brindley & Hart Builders", :in_review, nil},
               {"KQ-0149", "Ashcombe Homes", :in_review, nil},
               {"KQ-0150", "Wolds Living Ltd", :priced, 1_061_466},
               {"KQ-0151", "Trentside Schools Trust", :priced, 1_610_416},
               {"KQ-0152", "Pennine Hotels Group", :in_review, nil}
             ]

      assert quotes
             |> Enum.filter(&(&1.status == :declined))
             |> Enum.map(& &1.reference)
             |> Enum.sort() ==
               ~w(KQ-0130 KQ-0131 KQ-0132 KQ-0133 KQ-0134 KQ-0135 KQ-0137 KQ-0139 KQ-0141 KQ-0143)
    end

    test "leaves KQ-0147 where the demonstration starts: priced, its site confirmed, with its contact" do
      Seed.add("small")
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())
      quote = Enum.find(quotes, &(&1.reference == "KQ-0147"))
      [line] = quote.lines

      assert {quote.postcode, quote.contact_name, quote.requested_from_hint, quote.route,
              line.evaluation.crew_hours} ==
               {"LS2", "Joanne Pryce", ~D[2027-01-11], :auto, 96}
    end

    test "adds nothing the second time, in every profile" do
      for profile <- Seed.profiles() do
        added = Seed.add(profile)

        assert Seed.add(profile) ==
                 Enum.map(added, fn {key, command, _outcome} -> {key, command, :already} end)
      end
    end

    test "issues every command a person may issue, or says why not" do
      seeded = for {_key, command, _outcome} <- Seed.add("small"), into: MapSet.new(), do: command

      issued_by_people =
        for contract <- Registry.contracts(),
            {_capability, %{kind: :command, name: name}} <- Model.capabilities(contract),
            command = Model.module_for(contract, :command, name),
            command not in Seed.not_seeded(),
            into: MapSet.new(),
            do: command

      assert MapSet.difference(issued_by_people, seeded) == MapSet.new()
    end

    test "raises on an unknown profile, naming the ones it knows" do
      known = Enum.join(Seed.profiles(), ", ")

      assert_raise RuntimeError, "no sample profile huge: the seed knows #{known}", fn ->
        Seed.add("huge")
      end
    end

    test "refuses a production environment, whatever calls it" do
      assert_raise RuntimeError, @in_production, fn -> Seed.add("small", @production) end
    end
  end

  describe "run/1" do
    test "refuses where EHOS names no environment, before it starts anything" do
      for environment <- [nil, ""] do
        assert_raise RuntimeError, @unnamed, fn ->
          Seed.run(environment: environment, production_environments: ["production"])
        end
      end
    end

    test "refuses a production environment, before it starts anything" do
      assert_raise RuntimeError, @in_production, fn -> Seed.run(@production) end
    end
  end

  defp reader, do: Actor.credential("u-estimator", ["kestrow-sales.pipeline"])
end
