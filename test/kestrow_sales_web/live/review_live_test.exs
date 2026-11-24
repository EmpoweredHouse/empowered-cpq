defmodule KestrowSalesWeb.ReviewLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  @brindley "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0148"
  @ashcombe "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0149"
  @pennine "6e0d1a29-5b3c-4f1e-8a29-0c1a2b3c0152"

  setup do
    seeded()
    now(~U[2026-11-25 08:40:00Z])
    :ok
  end

  describe "the estimator's task" do
    test "shows each field with its reason, and the questions to ask", %{conn: conn} do
      {:ok, view, _html} = estimator(conn, @brindley)

      assert has_element?(view, "#row-quantity .badge", "Uncertain")
      assert has_element?(view, "#row-fire_rating .badge", "Missing")
      assert has_element?(view, "#row-height_mm", "Catalogue default")
      assert has_element?(view, "#summary", "5 reasons left")
      assert has_element?(view, "#q-fire_rating")
    end

    test "re-checks the line as the estimator types, recording nothing", %{conn: conn} do
      {:ok, view, _html} = estimator(conn, @brindley)

      view |> form("#line-form", fields: settled()) |> render_change()
      assert has_element?(view, "#summary", "1 reason left")

      # The quantity was read as "about 10": the estimator keeps it as theirs.
      view |> element("#confirm-quantity") |> render_click()

      assert has_element?(view, "#summary", "No reasons left · £10,065.10")
      assert has_element?(view, "#summary", "saving prices it: 10 doorsets, 31 crew hours")
      assert has_element?(view, "#nothing-to-ask")
    end

    test "saving the corrections prices the line, and opens the quote", %{conn: conn} do
      {:ok, view, _html} = estimator(conn, @brindley)

      view |> form("#line-form", fields: settled()) |> render_change()
      view |> element("#confirm-quantity") |> render_click()
      view |> form("#line-form") |> render_submit()

      assert has_element?(view, "#summary", "Saved · priced at £10,065.10")
      assert has_element?(view, "#open-quote")
    end

    test "records the questions asked, keeping the four-hour promise", %{conn: conn} do
      {:ok, view, _html} = estimator(conn, @pennine)

      view |> element("#record-asked") |> render_click()

      assert has_element?(view, "#asked")
      assert view |> element("#four-hour-promise") |> render() =~ "kept, asked"
    end

    test "an engineer reads the task, and changes nothing", %{conn: conn} do
      {:ok, view, _html} = conn |> signed_in("u-tom", :engineer) |> live(~p"/quotes/#{@brindley}")

      refute has_element?(view, "#save")
      refute has_element?(view, "#record-asked")
      assert has_element?(view, "#field-quantity[disabled]")
    end
  end

  describe "the engineer's review" do
    test "draws the rule's bands with the width asked, and the price if approved", %{conn: conn} do
      {:ok, view, _html} = engineer(conn, @ashcombe)

      assert has_element?(
               view,
               "#why h2",
               "1150 mm is wider than standard for an FD60 single leaf"
             )

      assert has_element?(view, "#why", "50 mm under the limit")
      assert view |> element("#price-if-approved") |> render() =~ "£5,140.50"
    end

    test "an approval prices the line, with the engineer's note", %{conn: conn} do
      {:ok, view, _html} = engineer(conn, @ashcombe)

      view
      |> form("#decision-form", decision: %{note: "Inside the tested range"})
      |> render_submit(%{"outcome" => "approve"})

      assert has_element?(view, "#approved", "Line approved")
      assert has_element?(view, "#approved", "Tom Hadley")
      assert has_element?(view, "#approved", "Inside the tested range")
      assert has_element?(view, "#open-quote")
    end

    test "a rejection sends the line back to the estimator", %{conn: conn} do
      {:ok, view, _html} = engineer(conn, @ashcombe)

      view
      |> form("#decision-form", decision: %{note: "Too wide for the closer"})
      |> render_submit(%{"outcome" => "reject"})

      assert has_element?(view, "#rejected", "Back to the estimator")
      assert has_element?(view, "#status-badge", "With an estimator")
    end

    test "an estimator reads the review, and decides nothing", %{conn: conn} do
      {:ok, view, _html} = estimator(conn, @ashcombe)

      assert has_element?(view, "#engineer")
      refute has_element?(view, "#approve")
      refute has_element?(view, "#reject")
    end
  end

  test "a line the reader did not read is filled by hand, and the rules check it", %{conn: conn} do
    Hammox.stub(KestrowSales.InquiryReaderMock, :read, fn _text, _on -> {:error, :unavailable} end)

    {:ok, actor} = EhOsContract.Auth.Session.actor(session("u-ruth", :estimator))
    quote_id = Ecto.UUID.generate()

    {:ok, ^quote_id} =
      KestrowSales.Quoting.receive_inquiry(actor, quote_id, %{
        "channel" => "email",
        "customer_name" => "Trentside Schools Trust",
        "raw_text" => "We need 16 new FD30 classroom doors, single leaf, 926 wide."
      })

    EhOsContract.Testing.drain()

    {:ok, view, _html} = estimator(conn, quote_id)
    assert has_element?(view, "#summary", "Nothing read yet")

    view
    |> form("#line-form",
      fields: %{quantity: "16", fire_rating: "FD30", leaves: "single", width_mm: "926"}
    )
    |> render_change()

    view |> form("#line-form") |> render_submit()

    assert has_element?(view, "#summary", "Saved · priced at")
    assert has_element?(view, "#open-quote")
  end

  defp settled do
    %{
      quantity: "10",
      fire_rating: "FD30",
      leaves: "single",
      width_mm: "926",
      glazing: "vision_panel_fire_rated"
    }
  end

  defp estimator(conn, id), do: conn |> signed_in("u-ruth", :estimator) |> live(~p"/quotes/#{id}")
  defp engineer(conn, id), do: conn |> signed_in("u-tom", :engineer) |> live(~p"/quotes/#{id}")
end
