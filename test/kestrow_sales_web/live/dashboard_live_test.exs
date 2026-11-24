defmodule KestrowSalesWeb.DashboardLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  setup do
    EhOsContract.Testing.drain()
    now(~U[2026-11-25 08:40:00Z])
    :ok
  end

  test "an empty log draws empty weeks, and no share of nothing", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/dashboard")

    assert texts(view, "#dashboard-caption") == ["12 weeks to Wed 25 Nov"]

    assert texts(view, "#hero") == [
             "Priced or asked within 4 hours – 0 of 0 kept 0 broken · 0 suspended"
           ]

    assert texts(view, "#tile-1, #tile-2, #tile-3") == [
             "Priced automatically – – last week",
             "Win rate – 0 of 0 answered",
             "Answered in 14 days – 0 of 0 · 0 lapsed"
           ]

    refute has_element?(view, "#tile-1 svg")

    assert texts(view, "#chart-weeks .eh-caption") == [
             "Automatic: – in the week of 7 Sep, – last week"
           ]

    assert texts(view, "#chart-hours circle") == []
    assert texts(view, "#funnel h2") == ["Where the 0 inquiries went"]

    assert texts(view, "#funnel li") == [
             "Received 0",
             "Priced 0",
             "Sent 0",
             "Accepted 0",
             "Handed over 0"
           ]

    assert texts(view, "#reasons li") == [
             "Missing 0",
             "Uncertain 0",
             "Non-standard 0",
             "Incompatible 0"
           ]
  end

  test "the seeded story counts in the weeks its quotes were received", %{conn: conn} do
    seeded()
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/dashboard")

    # The seed's 13 quotes, without Calder Vale's inquiry, which the demonstration types: KQ-0129
    # in the week of 26 October, two each in the weeks of 9 and 16 November, eight in this one.
    assert texts(view, "#hero") == [
             "Priced or asked within 4 hours 70% 7 of 10 kept 3 broken · 0 suspended · 3 due"
           ]

    assert texts(view, "#tile-1, #tile-2, #tile-3") == [
             "Priced automatically 38% 50% last week",
             "Win rate 100% 1 of 1 answered",
             "Answered in 14 days 100% 1 of 1 · 0 lapsed"
           ]

    assert has_element?(view, "#tile-1 svg polyline")

    assert texts(view, "#chart-weeks .eh-caption") == [
             "Automatic: – in the week of 7 Sep, 50% last week"
           ]

    assert length(texts(view, "#chart-hours circle.k-dot-kept")) == 2
    assert length(texts(view, "#chart-hours circle.k-dot-broken")) == 2
    assert texts(view, "#funnel h2") == ["Where the 13 inquiries went"]

    assert texts(view, "#funnel li") == [
             "Received 13",
             "Priced 8",
             "Sent 5",
             "Accepted 1",
             "Handed over 1"
           ]

    assert texts(view, "#reasons li") == [
             "Missing 5",
             "Uncertain 1",
             "Non-standard 2",
             "Incompatible 1"
           ]

    assert texts(view, "#reasons .eh-caption .k-mono") == ["6", "2"]
  end

  test "a quote received before the twelve weeks counts in none of them", %{conn: conn} do
    seeded()
    # The twelve weeks to 27 January begin on 9 November: KQ-0129, received in the week of 26
    # October and the one handed over, is left out.
    now(~U[2027-01-27 08:40:00Z])
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/dashboard")

    assert {texts(view, "#funnel h2"), texts(view, "#funnel li")} ==
             {["Where the 12 inquiries went"],
              ["Received 12", "Priced 7", "Sent 4", "Accepted 1", "Handed over 0"]}
  end

  test "the table shows the same weeks, as the charts' accessible twin", %{conn: conn} do
    seeded()
    {:ok, view, _html} = conn |> signed_in("u-tom", :engineer) |> live(~p"/dashboard")

    view |> element("#view-table") |> render_click()

    assert texts(view, "#table tbody td:first-child") == [
             "7 Sep",
             "14 Sep",
             "21 Sep",
             "28 Sep",
             "5 Oct",
             "12 Oct",
             "19 Oct",
             "26 Oct",
             "2 Nov",
             "9 Nov",
             "16 Nov",
             "23 Nov"
           ]

    assert texts(view, "#table tbody tr:nth-child(1) td") ==
             ["7 Sep", "0", "0", "–", "0", "–", "0", "0"]

    assert texts(view, "#table tbody tr:nth-child(8) td") ==
             ["26 Oct", "1", "1", "100%", "0", "–", "0", "0"]

    assert texts(view, "#table tbody tr:nth-child(12) td") ==
             ["23 Nov", "8", "3", "38%", "5", "1 h 50 m", "1", "0"]

    refute has_element?(view, "#charts")
  end
end
