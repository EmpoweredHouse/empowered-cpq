defmodule KestrowSales.DemoLoadTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  alias EhOsContract.{Actor, Testing}
  alias KestrowSales.DemoLoad

  @ruth "u-ruth"
  @tom "u-tom"

  @estimator ~w(receive_inquiry correct_line request_information confirm_site_details
                record_installation_estimate send_quote record_customer_acceptance
                record_handover pipeline quote_detail people)

  setup do
    # The first drain is the deploy: what the log held before it is history.
    Testing.drain()
    :ok
  end

  test "leaves through /api the pipeline the seed leaves, as the people the story names" do
    test = self()
    assert {:ok, loaded} = DemoLoad.run(config(), fn said -> send(test, {:said, said}) end)
    assert_received {:said, "kq-0129-handed-over: KQ-0129 handed over as KO-0091"}
    assert Process.get(:sent_to_field_service)

    assert {:ok, names} = KestrowSales.People.names(reader())
    assert names == %{@ruth => "Ruth Ellison", @tom => "Tom Hadley"}

    shown =
      for quote <- loaded do
        {quote["reference"], quote["customer_name"], String.to_existing_atom(quote["status"]),
         String.to_existing_atom(quote["route"]), quote["total"], quote["order_reference"]}
      end

    assert shown == KestrowSales.DemoPipeline.quotes()
  end

  test "sends field service no order it holds already, and records the number it gave" do
    Process.put(:held_by_field_service, true)

    assert {:ok, loaded} = DemoLoad.run(config(), fn _said -> :ok end)

    assert {Process.get(:sent_to_field_service), hd(loaded)["order_reference"]} ==
             {nil, "KO-0091"}
  end

  test "refuses an installation that holds quotes of its own" do
    {:ok, _receipt} =
      EhOsContract.call(
        {:command, "kestrow-sales.receive_inquiry"},
        Map.put(build(:leeds_inquiry), "quote_id", Ecto.UUID.generate()),
        actor: Actor.credential(@ruth, ["kestrow-sales.receive_inquiry"])
      )

    assert {:error, {:not_fresh, [_reference]}} = DemoLoad.run(config(), fn _said -> :ok end)
  end

  defp config do
    %{
      sales: "http://sales.test",
      field: "http://field.test",
      tokens: %{
        estimator: credential(@ruth, Enum.map(@estimator, &("kestrow-sales." <> &1))),
        engineer: credential(@tom, ["kestrow-sales.approve_line", "kestrow-sales.reject_line"]),
        administrator: credential("u-administrator", ["kestrow-sales.name_person"]),
        field: "field-credential"
      },
      req: [plug: &serve/1, retry: false],
      wait: &Testing.drain/0
    }
  end

  # Sales is this application's endpoint; field service takes an order as KO-0091, or holds it
  # already where the test says so. Req runs the plug in the test's process.
  defp serve(%Plug.Conn{host: "field.test", method: "POST"} = conn) do
    Process.put(:sent_to_field_service, true)
    Req.Test.json(conn, %{"events" => []})
  end

  defp serve(%Plug.Conn{host: "field.test"} = conn) do
    if Process.get(:sent_to_field_service) || Process.get(:held_by_field_service),
      do: Req.Test.json(conn, %{"row" => %{"order_reference" => "KO-0091"}}),
      else: Req.Test.json(conn, %{"row" => nil})
  end

  defp serve(conn), do: KestrowSalesWeb.Endpoint.call(conn, [])

  defp reader,
    do: Actor.credential("u-reader", ["kestrow-sales.pipeline", "kestrow-sales.people"])
end
