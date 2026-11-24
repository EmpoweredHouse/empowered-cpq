defmodule KestrowSalesWeb.InquiryLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Hammox
  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  @pennine "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0152"

  setup do
    EhOsContract.Testing.drain()
    now(~U[2026-11-25 08:31:00Z])
    :ok
  end

  test "a new inquiry waits for the customer's words", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    assert has_element?(view, "#status-line", "Not received yet")
    assert has_element?(view, "#read-inquiry")
    assert has_element?(view, "#rules", "Waits for the reading.")
    refute has_element?(view, "#new-inquiry")
  end

  test "an inquiry received is read, checked by the rules, and priced without a person", %{
    conn: conn
  } do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    view |> element("#channel-email") |> render_click()

    view
    |> form("#inquiry-form",
      inquiry: %{customer_name: "Calder Vale Construction Ltd", raw_text: calder_vale()}
    )
    |> render_submit()

    assert_patch(view)
    assert has_element?(view, "#reference", "KQ-0129")

    EhOsContract.Testing.drain()
    send(view.pid, :tick)

    assert has_element?(view, "#fields", "Double leaf")
    assert has_element?(view, "#rules", "Seals and a certified closer on every fire-rated leaf")
    assert has_element?(view, "#rules", "DS-SEAL-INT, DS-CLOSER-CERT")

    assert has_element?(
             view,
             "#rules",
             "FD60 double leaf: 85 minutes more to set out and fire-stop"
           )

    assert view |> render() =~ "Priced without a person"
    assert has_element?(view, "#next", "Open quote")
  end

  test "the reveal plays at the design's times, its places held until each value lands", %{
    conn: conn
  } do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    view
    |> form("#inquiry-form",
      inquiry: %{customer_name: "Calder Vale Construction Ltd", raw_text: calder_vale()}
    )
    |> render_submit()

    assert_patch(view)
    EhOsContract.Testing.drain()
    send(view.pid, :tick)

    # Nine fields from 450 ms, one each 300; checking at 3400; seven rules from 3760, one each
    # 360; the verdict at 6370.
    assert view |> element("#fields li:first-child .k-until") |> render() =~ "450ms"
    assert view |> element("#fields li:first-child .k-rise") |> render() =~ "450ms"
    assert view |> element("#fields li:last-child .k-until") |> render() =~ "2850ms"
    assert view |> element("#status-line .k-until") |> render() =~ "· reading"
    assert view |> element("#status-line .k-between") |> render() =~ "3400ms, 6370ms"
    assert view |> element("#status-line .k-fade") |> render() =~ "read and checked"
    assert view |> element("#rules-wait-live-0") |> render() =~ "3760ms"
    assert view |> element("#rule-live-0-6") |> render() =~ "5920ms"
    assert view |> element("#next") |> render() =~ "6370ms"
  end

  test "the demonstration's inquiry, typed after the seed, is numbered next and priced", %{
    conn: conn
  } do
    seeded()
    now(~U[2026-11-25 08:41:00Z])

    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    view
    |> form("#inquiry-form",
      inquiry: %{customer_name: "Calder Vale Construction Ltd", raw_text: calder_vale()}
    )
    |> render_submit()

    assert_patch(view)
    assert has_element?(view, "#reference", "KQ-0152")

    EhOsContract.Testing.drain()
    send(view.pid, :tick)

    assert view |> render() =~ "£30,750.72"
    assert view |> render() =~ "12 doorsets · 96 crew hours"
  end

  test "an inquiry without the customer's words is refused under the button", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    view |> form("#inquiry-form", inquiry: %{customer_name: "", raw_text: ""}) |> render_submit()

    assert has_element?(view, "#receive-error")
  end

  test "an inquiry read and sent to an estimator says why, and opens the estimator's task", %{
    conn: conn
  } do
    seeded()
    now(~U[2026-11-25 08:40:00Z])

    {:ok, view, _html} =
      conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/#{@pennine}")

    assert view |> render() =~ "Goes to an estimator"
    assert has_element?(view, "#field-static-0-leaves", "Not read")
    assert has_element?(view, "#field-static-0-window", "Not read")
    assert has_element?(view, "#next", "Open the estimator task")
  end

  test "an inquiry the reader could not read says so, and offers to fill it by hand", %{
    conn: conn
  } do
    stub(KestrowSales.InquiryReaderMock, :read, fn _text, _received_on ->
      {:error, :unavailable}
    end)

    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    view
    |> form("#inquiry-form",
      inquiry: %{customer_name: "Trentside Schools Trust", raw_text: "16 FD30 doors"}
    )
    |> render_submit()

    now(~U[2026-11-25 08:32:00Z])
    send(view.pid, :tick)

    assert has_element?(view, "#unavailable", "Nothing was read")
    assert has_element?(view, "#by-hand")
  end

  test "an engineer is not offered to receive an inquiry", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-tom", :engineer) |> live(~p"/inquiries/new")

    view
    |> form("#inquiry-form", inquiry: %{customer_name: "Someone", raw_text: "A door"})
    |> render_submit()

    assert view |> element("#receive-error") |> render() =~ "does not allow"
  end
end
