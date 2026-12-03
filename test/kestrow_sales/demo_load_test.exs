defmodule KestrowSales.DemoLoadTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false
  use EhosContract.Auth.Testing

  alias EhosContract.Actor
  alias KestrowSales.DemoLoad

  @ruth "u-ruth"
  @tom "u-tom"

  @estimator ~w(receive_inquiry correct_line request_information confirm_site_details
                record_installation_estimate send_quote record_customer_acceptance
                pipeline quote_detail)

  setup do
    # The first drain is the deploy: what the log held before it is history.
    drain()
    :ok
  end

  test "leaves through /api the pipeline the seed leaves, as the people the story names" do
    test = self()
    assert {:ok, loaded} = DemoLoad.run(config(), fn said -> send(test, {:said, said}) end)
    assert_received {:said, "kq-0129-accepted"}

    shown =
      for quote <- loaded do
        {quote["reference"], quote["customer_name"], String.to_existing_atom(quote["status"]),
         String.to_existing_atom(quote["route"]), quote["total"]}
      end

    assert shown == KestrowSales.DemoPipeline.quotes()
  end

  test "stops at a step whose role it has no credential for, naming the role and no credential" do
    config = %{config() | tokens: %{config().tokens | engineer: nil}}

    assert DemoLoad.run(config, fn _said -> :ok end) ==
             {:error, {"kq-0136-approved", {:no_credential, :engineer}}}
  end

  test "refuses an installation that holds quotes of its own" do
    {:ok, _receipt} =
      EhosContract.call(
        {:command, "kestrow-sales.receive_inquiry"},
        Map.put(build(:leeds_inquiry), "quote_id", Ecto.UUID.generate()),
        actor: Actor.credential(@ruth, ["kestrow-sales.receive_inquiry"])
      )

    assert {:error, {:not_fresh, [_reference]}} = DemoLoad.run(config(), fn _said -> :ok end)
  end

  defp config do
    %{
      sales: "http://sales.test",
      tokens: %{
        estimator: credential(@ruth, Enum.map(@estimator, &("kestrow-sales." <> &1))),
        engineer: credential(@tom, ["kestrow-sales.approve_line", "kestrow-sales.reject_line"])
      },
      req: [plug: &KestrowSalesWeb.Endpoint.call(&1, []), retry: false],
      wait: &drain/0
    }
  end
end
