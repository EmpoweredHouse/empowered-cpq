defmodule KestrowSalesWeb.DashboardTest do
  use ExUnit.Case, async: true

  import KestrowSales.Factories

  alias KestrowSales.Quoting.Weeks
  alias KestrowSalesWeb.Dashboard

  @now ~U[2026-11-25 08:40:00Z]

  test "the twelve weeks end at midnight in London, an hour before UTC's in summer" do
    # The pipeline is read up to that moment: in summer, 23:00 UTC on the window's last Sunday.
    assert Dashboard.until(Dashboard.window("2026-07-01", @now)) == ~U[2026-07-05 23:00:00Z]
    assert Dashboard.until(Dashboard.window("2026-11-04", @now)) == ~U[2026-11-09 00:00:00Z]
  end

  test "‹ two weeks from the weeks' reach goes back two, and no further from there" do
    # From 25 November 2026, the weeks reach back to the window that ends in 10 February 2025's week.
    assert Dashboard.window("2025-02-24", @now) == %{
             from: ~D[2024-12-09],
             last: ~D[2025-02-24],
             this_week: ~D[2026-11-23],
             back: ~D[2025-02-10],
             forward: ~D[2025-03-24]
           }

    assert Dashboard.window("2025-02-10", @now) == %{
             from: ~D[2024-11-25],
             last: ~D[2025-02-10],
             this_week: ~D[2026-11-23],
             back: nil,
             forward: ~D[2025-03-10]
           }
  end

  test "a past window counts a quote as priced only if it was priced before the window ended" do
    # Both received on Sunday 8 November, the last day of the weeks to it; one priced after midnight.
    window = Dashboard.window("2026-11-02", @now)

    quotes = [
      priced("q-in", ~U[2026-11-08 23:00:00Z]),
      priced("q-after", ~U[2026-11-09 00:30:00Z])
    ]

    assert Dashboard.build(Weeks.weeks(quotes, window.from, @now), quotes, @now, window).funnel ==
             [
               {"Received", 2},
               {"Priced", 1},
               {"Sent", 0},
               {"Accepted", 0},
               {"Handed over", 0}
             ]
  end

  defp priced(quote_id, priced_at) do
    build(:accepted_quote,
      quote_id: quote_id,
      status: :priced,
      route: :auto,
      received_at: ~U[2026-11-08 21:00:00Z],
      priced_at: priced_at
    )
  end
end
