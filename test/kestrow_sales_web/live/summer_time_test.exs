defmodule KestrowSalesWeb.SummerTimeTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  test "the top bar tells London's day and time, past midnight in summer time", %{conn: conn} do
    # 23:30 UTC on Tuesday 1 June 2027 is 00:30 on Wednesday 2 June in London.
    now(~U[2027-06-01 23:30:00Z])

    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert render(view) =~ "Wed 2 Jun · 00:30"
  end
end
