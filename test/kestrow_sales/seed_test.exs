defmodule KestrowSales.SeedTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSales.DataCase, async: false

  alias EhOsContract.{Actor, Model, Registry}
  alias KestrowSales.Contracts.Quoting
  alias KestrowSales.Contracts.Quoting.Events.InquiryRead

  alias KestrowSales.Contracts.Quoting.Commands.{
    ConfirmSiteDetails,
    CorrectLine,
    ReceiveInquiry,
    RecordCustomerAcceptance,
    RecordCustomerDecline,
    RecordInstallationEstimate,
    RequestInformation,
    SendQuote
  }

  alias KestrowSales.Seed

  @production [environment: "production", production_environments: ["production"]]
  @in_production "sample data is an ephemeral environment's, never production's"
  @unnamed "EHOS_ENVIRONMENT names no environment, so the seed does not run"

  describe "add/2" do
    test "adds the small profile's facts to a database with none" do
      assert Seed.add("small") == [
               {"leeds-received", ReceiveInquiry, :added},
               {"leeds-read", InquiryRead, :added},
               {"leeds-site", ConfirmSiteDetails, :added},
               {"schools-received", ReceiveInquiry, :added},
               {"schools-read", InquiryRead, :added},
               {"plant-room-received", ReceiveInquiry, :added},
               {"plant-room-read", InquiryRead, :added},
               {"changing-rooms-received", ReceiveInquiry, :added},
               {"changing-rooms-read", InquiryRead, :added},
               {"changing-rooms-site", ConfirmSiteDetails, :added},
               {"changing-rooms-estimate", RecordInstallationEstimate, :added},
               {"changing-rooms-sent", SendQuote, :added},
               {"changing-rooms-accepted", RecordCustomerAcceptance, :added},
               {"offices-received", ReceiveInquiry, :added},
               {"offices-read", InquiryRead, :added},
               {"offices-asked", RequestInformation, :added},
               {"offices-answered", CorrectLine, :added},
               {"offices-site", ConfirmSiteDetails, :added},
               {"offices-estimate", RecordInstallationEstimate, :added},
               {"offices-sent", SendQuote, :added},
               {"offices-declined", RecordCustomerDecline, :added}
             ]
    end

    test "gives each sample quote a reference of its own" do
      Seed.add("small")
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())
      references = Enum.map(quotes, & &1.reference)

      assert Enum.uniq(references) == references
    end

    test "leaves each demonstration inquiry where its rules send it" do
      Seed.add("small")
      {:ok, quotes} = EhOsContract.query(Quoting, %Quoting.Queries.Pipeline{}, actor: reader())

      assert quotes |> Enum.map(&{&1.customer_name, &1.status}) |> Enum.sort() == [
               {"Aire Street Properties Ltd", :declined},
               {"Calder Valley Schools Trust", :in_review},
               {"Don Valley Engineering Ltd", :in_review},
               {"Harrowgate Construction Ltd", :priced},
               {"Pennine Leisure Ltd", :accepted}
             ]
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
