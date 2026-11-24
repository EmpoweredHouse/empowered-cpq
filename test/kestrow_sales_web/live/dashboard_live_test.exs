defmodule KestrowSalesWeb.DashboardLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  alias KestrowSalesWeb.DashboardHistory

  setup do
    EhOsContract.Testing.drain()
    now(~U[2026-11-25 08:40:00Z])
    :ok
  end

  test "twelve weeks, the eleven before the log labelled as demonstration data", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/dashboard")

    assert view |> element("#dashboard-caption") |> render() =~
             "12 weeks to Wed 25 Nov · history before 23 Nov: demo data"

    assert view |> element("#hero") |> render() =~ "98%"

    assert view |> element("#chart-weeks") |> render() =~
             "Automatic: 46% in early September, 68% last week"

    assert view |> element("#tile-1") |> render() =~ "68% last week"
    assert has_element?(view, "#funnel h2", "Where the 304 inquiries went")
  end

  test "the week the log holds counts the quotes received in it", %{conn: conn} do
    seeded()
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/dashboard")

    # The design's figures, once the week the seed records is added to its history, but for
    # Calder Vale's inquiry, which the demonstration types: 313 inquiries and 298 of 305 kept then.
    assert has_element?(view, "#funnel h2", "Where the 312 inquiries went")
    assert view |> element("#hero") |> render() =~ "297 of 304 kept"
    assert view |> element("#hero") |> render() =~ "7 broken · 5 suspended · 3 due"
    assert view |> element("#reasons") |> render() =~ "On 138 lines"
    assert has_element?(view, "#chart-weeks", "23 Nov")
  end

  test "the table shows the same weeks, as the charts' accessible twin", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-tom", :engineer) |> live(~p"/dashboard")

    view |> element("#view-table") |> render_click()

    assert has_element?(view, "#table td", "7 Sep")
    assert has_element?(view, "#table td", "16 Nov")
    refute has_element?(view, "#charts")
  end

  test "the history draws the design's dots, from its seeded random numbers" do
    [first | _] = DashboardHistory.weeks()
    dot = hd(first.dots)

    assert {Float.round(57 + dot.dx, 1), Float.round(dot.h, 3)} == {54.6, 0.941}
    assert Float.round(first.median, 3) == 1.806
  end
end
