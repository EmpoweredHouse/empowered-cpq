defmodule KestrowSalesWeb.QuoteLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Hammox
  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  @ironbridge "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0145"
  @brindley "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0148"

  setup do
    seeded()
    now(~U[2026-11-25 08:40:00Z])
    :ok
  end

  describe "a quote priced without a person" do
    test "shows its line, the parts a rule added, and the price's parts", %{conn: conn} do
      quote_id = typed(conn)

      {:ok, view, _html} =
        conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{quote_id}")

      assert view |> element("#quote h1") |> render() =~ "Calder Vale Construction Ltd"
      assert has_element?(view, "#line-line-1 h2", "12 × FD60 double-leaf doorset")
      assert has_element?(view, "#line-line-1 tr.is-rule td.sku", "DS-SEAL-INT")
      assert has_element?(view, "#line-line-1 tr.is-rule td.sku", "DS-CLOSER-CERT")
      assert view |> element("#total") |> render() =~ "£30,750.72"
      assert view |> element("#price") |> render() =~ "96 h × £52.00"
    end

    test "asks field service for a window as the person, and shows the estimate", %{conn: conn} do
      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, fn _session, request ->
        assert request.postcode == "TF3 3BJ"
        {:ok, build(:installation_estimate, limited_by: :crew, qualified_installers: 5)}
      end)

      {:ok, view, _html} =
        conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{@ironbridge}")

      confirm_site(view)

      view |> element("#check-window") |> render_click()
      assert has_element?(view, "#installation .badge", "Asking")

      render_async(view, 3_000)

      assert view |> element("#estimate-range") |> render() =~ "Mon 18 – Tue 26 Jan 2027"
      assert has_element?(view, "#installation", "recorded")
      assert has_element?(view, "#to-send", "Send quote")
    end

    test "says so when field service does not answer, and records nothing", %{conn: conn} do
      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, fn _session,
                                                                              _request ->
        {:error, :unavailable}
      end)

      {:ok, view, _html} =
        conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{@ironbridge}")

      confirm_site(view)
      view |> element("#check-window") |> render_click()
      render_async(view, 3_000)

      assert view |> element("#estimate-failed") |> render() =~
               "Field service did not answer. Nothing was recorded."

      assert has_element?(view, "#send-disabled")
    end

    test "refuses dates that end before they start, under the button", %{conn: conn} do
      {:ok, view, _html} =
        conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{@ironbridge}")

      view
      |> form("#site-form", site: %{site_address: "Stafford Park, Telford", postcode: "TF3 3BJ"})
      |> render_submit(%{site: %{requested_from: "2026-12-18", requested_to: "2026-12-07"}})

      assert view |> element("#site-error") |> render() =~ "end on or after the day it starts"
    end

    test "an engineer reads it, and is offered none of the estimator's steps", %{conn: conn} do
      {:ok, view, _html} =
        conn |> signed_in("u-tom", :engineer) |> live(~p"/quotes/#{@ironbridge}")

      refute has_element?(view, "#check-window")
      refute has_element?(view, "#confirm-site")
      refute has_element?(view, "#new-inquiry")
    end
  end

  test "a quote with a line for an estimator opens as the estimator's task", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{@brindley}")

    assert has_element?(view, "#estimator")
  end

  test "a quote nobody may read sends the person back to the pipeline", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/"}}} =
             conn
             |> signed_in("someone", ["kestrow-sales.pipeline"])
             |> live(~p"/quotes/#{@ironbridge}")
  end

  # The demonstration's inquiry, typed as the presenter types it, then read and priced.
  defp typed(conn) do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/inquiries/new")

    view
    |> form("#inquiry-form",
      inquiry: %{customer_name: "Calder Vale Construction Ltd", raw_text: calder_vale()}
    )
    |> render_submit()

    "/inquiries/" <> quote_id = assert_patch(view)
    EhOsContract.Testing.drain()
    quote_id
  end

  defp confirm_site(view) do
    view
    |> form("#site-form",
      site: %{site_address: "Stafford Park distribution hub, Telford", postcode: "TF3 3BJ"}
    )
    |> render_submit(%{site: %{requested_from: "2027-01-11", requested_to: "2027-01-29"}})

    assert view |> element("#site-confirmed") |> render() =~ ~r/Confirmed \S/
  end
end
