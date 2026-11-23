defmodule KestrowSales.FieldServiceStubTest do
  # Development's field service, held to the behaviour the real one keeps.
  use KestrowSales.DataCase, async: true
  use Hammox.Protect, module: KestrowSales.FieldServiceStub, behaviour: KestrowSales.FieldService

  import Hammox

  setup do
    stub(KestrowSales.ClockMock, :today, fn -> ~D[2026-11-24] end)
    :ok
  end

  test "the start is the later of the parts being in and the day asked for" do
    assert estimate_installation_window(%{}, request(requested_from: ~D[2026-12-01])) ==
             {:ok,
              %{
                earliest_start: ~D[2026-12-15],
                estimated_end: ~D[2026-12-19],
                limited_by: :parts,
                qualified_installers: 4
              }}
  end

  test "few installers qualified limit the start to a week after the parts" do
    assert {:ok, %{limited_by: :crew, qualified_installers: 2, earliest_start: ~D[2027-01-18]}} =
             estimate_installation_window(
               %{},
               request(required_qualifications: ["electrician"], parts_lead_days: 5)
             )
  end

  test "the day asked for, after the parts are in, is the start" do
    assert {:ok, %{earliest_start: ~D[2027-01-11], limited_by: :parts}} =
             estimate_installation_window(%{}, request([]))
  end

  test "an order is taken, and reads as received" do
    assert accept_order(%{}, build(:order)) == :ok
    assert {:ok, %{stage: "received", crew_assigned: false}} = order_status(%{}, "o-1")
  end

  defp request(changes) do
    Map.merge(
      %{
        required_qualifications: ["fire_door_installer"],
        install_hours: 79,
        parts_lead_days: 21,
        requested_from: ~D[2027-01-11],
        postcode: "LS4 2QB"
      },
      Map.new(changes)
    )
  end
end
