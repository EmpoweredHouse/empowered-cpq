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

    # The Sales design's pipeline at 08:40 on 25 November: references, customers, stages, routes
    # and amounts, from the catalogue; the numbers between are ones the sequence skips.
    test "reproduces the design's pipeline, without the security quotes" do
      Seed.add("small")
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())

      shown =
        for quote <- Enum.sort_by(quotes, & &1.reference) do
          {quote.reference, quote.customer_name, quote.status, quote.route, quote.total,
           quote.order_reference}
        end

      assert shown == KestrowSales.DemoPipeline.quotes()
    end

    test "stamps each step at its time in the story, moved so the story's 08:40 is now" do
      now = ~U[2026-12-02 08:40:00Z]
      Seed.add("small", Keyword.put(config(), :now, now))
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())
      quotes = Map.new(quotes, &{&1.reference, &1})

      # A week later than the story: KQ-0144 came in 21 hours before now and is still unanswered;
      # KQ-0136, sent 13 days before now, is valid through tomorrow and lapses the day after.
      assert {quotes["KQ-0144"].received_at, quotes["KQ-0144"].priced_at,
              quotes["KQ-0136"].sent_at, quotes["KQ-0136"].valid_until} ==
               {~U[2026-12-01 11:40:00.000000Z], nil, ~U[2026-11-19 15:00:00.000000Z],
                ~D[2026-12-02]}
    end

    test "leaves KQ-0147 where the demonstration starts, and KQ-0129 handed over as KO-0091" do
      Seed.add("small")
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())
      quotes = Map.new(quotes, &{&1.reference, &1})
      [line] = quotes["KQ-0147"].lines

      assert {quotes["KQ-0147"].postcode, quotes["KQ-0147"].contact_name,
              quotes["KQ-0147"].requested_from_hint, line.evaluation.crew_hours,
              quotes["KQ-0129"].order_reference} ==
               {"LS2", "Joanne Pryce", ~D[2027-01-11], 96, "KO-0091"}
    end

    test "names the design's people" do
      Seed.add("small")
      reader = Actor.credential("u-estimator", ["kestrow-sales.people"])

      assert KestrowSales.People.names(reader) == {:ok, KestrowSales.Demo.people()}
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

  defp config, do: Application.fetch_env!(:kestrow_sales, Seed)
end
