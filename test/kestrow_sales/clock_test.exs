defmodule KestrowSales.ClockTest do
  # The real clock, held to its behaviour's types by Hammox.
  use ExUnit.Case, async: true
  use Hammox.Protect, module: KestrowSales.ClockImpl, behaviour: KestrowSales.Clock

  alias KestrowSales.Clock

  test "tells the time in UTC, and the date in London" do
    assert %DateTime{time_zone: "Etc/UTC"} = now()
    assert today() == Clock.date(DateTime.utc_now())
  end

  test "a day in London is a day of London's clock, an hour ahead of UTC in summer" do
    assert Enum.map(
             [~U[2027-06-01 23:30:00Z], ~U[2027-06-01 22:59:00Z], ~U[2026-12-01 23:30:00Z]],
             &Clock.date/1
           ) == [~D[2027-06-02], ~D[2027-06-01], ~D[2026-12-01]]
  end
end
