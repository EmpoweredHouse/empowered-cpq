defmodule KestrowSalesWeb.DashboardTest do
  use ExUnit.Case, async: true

  alias KestrowSalesWeb.Dashboard

  @now ~U[2026-11-25 08:40:00Z]

  test "the twelve weeks end at midnight in London, an hour before UTC's in summer" do
    # The pipeline is read up to that moment: in summer, 23:00 UTC on the window's last Sunday.
    assert Dashboard.until(Dashboard.window("2026-07-01", @now)) == ~U[2026-07-05 23:00:00Z]
    assert Dashboard.until(Dashboard.window("2026-11-04", @now)) == ~U[2026-11-09 00:00:00Z]
  end

  test "‹ two weeks from the weeks' reach goes back two, and no further from there" do
    # From 25 November 2026, the weeks reach back to the window that ends in 10 February 2025's week.
    assert Dashboard.window("2025-02-24", @now).back == ~D[2025-02-10]
    assert Dashboard.window("2025-02-10", @now).back == nil
  end
end
