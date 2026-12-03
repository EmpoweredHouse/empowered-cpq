defmodule KestrowSales.SeedTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSales.DataCase, async: false

  alias EhosContract.{Actor, Model, Registry}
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
      {:ok, quotes} = EhosContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())

      shown =
        for quote <- Enum.sort_by(quotes, & &1.reference) do
          {quote.reference, quote.customer_name, quote.status, quote.route, quote.total}
        end

      assert shown == KestrowSales.DemoPipeline.quotes()
    end

    test "stamps each step at its time in the story, moved so the story's 08:40 is now" do
      Hammox.stub(KestrowSales.ClockMock, :now, fn -> ~U[2026-12-02 08:40:00Z] end)
      Seed.add("small")
      {:ok, quotes} = EhosContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())
      quotes = Map.new(quotes, &{&1.reference, &1})

      # A week later than the story: KQ-0144 came in 21 hours before now and is still unanswered;
      # KQ-0136, sent 13 days before now, is valid through today and lapses tomorrow.
      assert {quotes["KQ-0144"].received_at, quotes["KQ-0144"].priced_at,
              quotes["KQ-0136"].sent_at, quotes["KQ-0136"].valid_until} ==
               {~U[2026-12-01 11:40:00.000000Z], nil, ~U[2026-11-19 15:00:00.000000Z],
                ~D[2026-12-02]}
    end

    test "leaves Calder Vale's inquiry to the demonstration, and KQ-0129 handed over as its order" do
      Seed.add("small")
      {:ok, quotes} = EhosContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())
      holme_moss = Enum.find(quotes, &(&1.reference == "KQ-0129"))

      # Field service's demonstration knows the order as KO-0091, under this id.
      assert {Enum.filter(quotes, &(&1.customer_name =~ "Calder Vale")), holme_moss.status,
              holme_moss.order_id} ==
               {[], :handed_over, "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000091"}
    end

    # An ephemeral environment has the key for Claude, and the effect's jobs run once its queues
    # start: the seed's readings are by phrases, and no job asks the reader again.
    test "never asks the inquiry reader, also once the effect's jobs run" do
      test = self()

      Hammox.stub(KestrowSales.InquiryReaderMock, :read, fn text, received_on ->
        send(test, {:asked, received_on})
        KestrowSales.InquiryReaderImpl.read(text, received_on)
      end)

      Seed.add("small")
      readings = Enum.count(KestrowSales.Demo.steps(), &Map.has_key?(&1, :read))

      # The jobs ran, each to its end, and none asked the reader.
      assert Oban.drain_queue(queue: :events) ==
               %{success: readings, failure: 0, discard: 0, cancelled: 0, snoozed: 0}

      refute_received {:asked, _received_on}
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
