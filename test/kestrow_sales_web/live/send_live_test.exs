defmodule KestrowSalesWeb.SendLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Hammox
  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  @holme_moss "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0129"
  @kelham "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0136"
  @wharfedale "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0140"
  @ironbridge "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0145"

  setup do
    seeded()
    now(~U[2026-11-25 08:40:00Z])
    :ok
  end

  test "a quote sent and waiting shows the customer's document and the fourteen-day clock", %{
    conn: conn
  } do
    {:ok, view, _html} = send_page(conn, @kelham)

    assert view |> element("#document") |> render() =~ "Quotation KQ-0136"
    assert view |> element("#answer-promise") |> render() =~ "14-day promise, due"
    assert has_element?(view, "#accept")
    assert has_element?(view, "#open-decline")
  end

  test "the top bar's clock moves on as the minute turns, while the page stays open", %{
    conn: conn
  } do
    {:ok, view, _html} = send_page(conn, @kelham)
    assert has_element?(view, "#clock", "08:40")

    now(~U[2026-11-25 08:41:00Z])
    send(view.pid, KestrowSalesWeb.SignedIn.minute())

    assert has_element?(view, "#clock", "08:41")
  end

  test "an acceptance hands the order over, and reads its progress back", %{conn: conn} do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok, build(:order_status, order_reference: "KO-0094", stage: "received")}
    end)

    {:ok, view, _html} = send_page(conn, @wharfedale)
    view |> element("#accept") |> render_click()
    render_async(view, 3_000)

    assert has_element?(view, "#status-badge", "Handed over")
    assert has_element?(view, "#step-handover .badge", "Handed over")
    assert has_element?(view, "#handover-line", "Sent to field service as an order")
    assert has_element?(view, "#order-stage", "Received")
    assert has_element?(view, "#order h2", "Order KO-0094")
  end

  test "an order field service has not taken yet says so, until a refresh finds it", %{
    conn: conn
  } do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:error, :not_found}
    end)

    {:ok, view, _html} = send_page(conn, @wharfedale)
    view |> element("#accept") |> render_click()
    render_async(view, 3_000)

    assert has_element?(view, "#order-not-taken", "Field service has not taken the order yet")

    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok, build(:order_status)}
    end)

    view |> element("#refresh") |> render_click()
    render_async(view, 3_000)

    refute has_element?(view, "#order-not-taken")
    assert has_element?(view, "#order-stage")
  end

  test "a decline is recorded with the customer's reason", %{conn: conn} do
    {:ok, view, _html} = send_page(conn, @kelham)

    view |> element("#open-decline") |> render_click()

    view
    |> form("#decline-form", decline: %{note: "Went with a cheaper quote"})
    |> render_submit()

    assert has_element?(view, "#status-badge", "Declined")
    assert has_element?(view, "#answer-line", "Went with a cheaper quote")
    assert has_element?(view, "#handover-line", "Nothing to hand over")
  end

  test "a quote handed over earlier reads its order's progress when it opens", %{conn: conn} do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok,
       build(:order_status,
         order_reference: "KO-0091",
         stage: "scheduled",
         confirmed_by: %{id: "u-rachel", name: "Rachel Hirst"},
         crew_assigned: true,
         crew: ["Dan Whitfield", "Joe Barraclough"],
         reached: %{
           "received_at" => "2026-11-25T08:10:00Z",
           "window_confirmed_at" => "2026-11-25T08:14:00Z"
         }
       )}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    assert has_element?(view, "#order-stage", "Scheduled")
    assert has_element?(view, "#order-progress", "Dan Whitfield")
    assert view |> element("#order-progress") |> render() =~ "Mon 18 – Tue 26 Jan 2027"
    assert view |> element("#order-progress") |> render() =~ "confirmed 08:14 by Rachel Hirst"
  end

  # KQ-0129's customer asked for 30 November to 4 December 2026.
  test "a window confirmed on other dates than asked says it moved", %{conn: conn} do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok,
       build(:order_status,
         confirmed_from: ~D[2027-02-01],
         confirmed_to: ~D[2027-02-12],
         confirmed_by: %{id: "u-rachel", name: "Rachel Hirst"}
       )}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    assert view |> element("#order-progress") |> render() =~ "Mon 1 – Fri 12 Feb 2027"
    assert view |> element("#order-progress") |> render() =~ "by Rachel Hirst"

    assert view |> element("#window-moved") |> render() =~
             "Moved from 30 Nov–4 Dec 2026, the dates the customer asked for."
  end

  test "a window confirmed as asked says nothing more", %{conn: conn} do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok, build(:order_status, confirmed_from: ~D[2026-11-30], confirmed_to: ~D[2026-12-04])}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    assert has_element?(view, "#order-progress", "Mon 30 Nov – Fri 4 Dec 2026")
    refute has_element?(view, "#window-moved")
    refute has_element?(view, "#window-proposed")
  end

  test "a window field service proposed waits for the customer, not confirmed", %{conn: conn} do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok,
       build(:order_status,
         status: "window_proposed",
         confirmed_from: nil,
         confirmed_to: nil,
         proposed_from: ~D[2027-02-01],
         proposed_to: ~D[2027-02-12]
       )}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    assert has_element?(view, "#order-progress", "Not confirmed yet")
    assert has_element?(view, "#order-progress", "field service proposed other dates")

    assert view |> element("#window-proposed") |> render() =~
             "Field service proposed Mon 1 – Fri 12 Feb 2027, waiting for the customer."

    refute has_element?(view, "#window-moved")
  end

  test "a refresh reads the order again, its progress bar shown one pass at least", %{
    conn: conn
  } do
    stub(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok, build(:order_status, order_reference: "KO-0091")}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    started = System.monotonic_time(:millisecond)
    view |> element("#refresh") |> render_click()
    assert has_element?(view, "#order .k-meter")

    render_async(view, 3_000)

    assert System.monotonic_time(:millisecond) - started >= 900
    refute has_element?(view, "#order .k-meter")
    assert has_element?(view, "#order-stage")
  end

  test "a window field service names nobody for shows when it was confirmed alone", %{
    conn: conn
  } do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:ok,
       build(:order_status,
         reached: %{"window_confirmed_at" => "2026-11-25T08:14:00Z"}
       )}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    assert view |> element("#order-progress") |> render() =~ ~r|confirmed 08:14\s*</dd>|
  end

  test "field service not answering a read says so, and keeps the page", %{conn: conn} do
    expect(KestrowSales.FieldServiceMock, :order_status, fn _session, _order_id ->
      {:error, :unavailable}
    end)

    {:ok, view, _html} = send_page(conn, @holme_moss)
    render_async(view, 3_000)

    assert has_element?(view, "#order-unreachable", "Could not read field service")
  end

  test "a quote without an estimate cannot be sent yet", %{conn: conn} do
    {:ok, view, _html} = send_page(conn, @ironbridge)

    assert has_element?(view, "#send-quote[disabled]")
  end

  test "an engineer sees the steps, and records none of them", %{conn: conn} do
    {:ok, view, _html} =
      conn |> signed_in("u-tom", :engineer) |> live(~p"/quotes/#{@kelham}/send")

    refute has_element?(view, "#accept")
    refute has_element?(view, "#open-decline")
  end

  defp send_page(conn, quote_id),
    do: conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{quote_id}/send")
end
