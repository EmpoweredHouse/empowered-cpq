defmodule KestrowSalesWeb.PipelineLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  @morning ~U[2026-11-25 08:40:00Z]

  setup do
    seeded(@morning)
    now(@morning)
    :ok
  end

  test "a visitor is sent to sign in through EHOS", %{conn: conn} do
    conn = conn |> put_req_header("accept", "text/html") |> get(~p"/")

    assert redirected_to(conn, 302) == "/auth/ehos/sign-in?return_to=%2F"
  end

  test "the product name links back to the pipeline", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert has_element?(
             view,
             "a[href='/'][aria-label='Empowered CPQ, pipeline']",
             "Empowered CPQ"
           )
  end

  test "an estimator sees every quote in its stage's column, with the four-hour clocks", %{
    conn: conn
  } do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert view |> element("#pipeline-summary") |> render() =~ "13 quotes"
    assert has_element?(view, "#column-in_review [id$=\"-in_review-#{id("KQ-0148")}\"]")
    assert has_element?(view, "#column-priced a", "KQ-0149")
    assert has_element?(view, "#column-sent a", "KQ-0136")
    assert has_element?(view, "#column-priced a", "£10,614.66")
    assert view |> element("#column-priced a", "KQ-0149") |> render() =~ "at once"
    assert view |> element("#column-sent a", "KQ-0136") |> render() =~ "due tomorrow"

    # Received at 06:50, it has 2 h 10 m of its four hours left at 08:40.
    assert view |> element("#column-in_review a", "KQ-0147") |> render() =~ "2 h 10 m left"
    assert view |> element("#column-in_review a", "KQ-0147") |> render() =~ "about 10"

    assert view |> element("#column-in_review a", "KQ-0144") |> render() =~
             "Standard glass in FD30"

    assert view |> element("#column-in_review a", "KQ-0148") |> render() =~
             "Width 1150, non-standard"

    assert has_element?(view, "#new-inquiry")
    assert has_element?(view, "#person-menu", "Ruth Ellison")
  end

  test "the promise line counts the four-hour promises running and those awaiting an answer",
       %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert view |> element("#promise-four-hours") |> render() =~ "running"
    assert view |> element("#promise-fourteen-days") |> render() =~ "4 awaiting an answer"
    assert view |> element("#promise-fourteen-days") |> render() =~ "Thu 26"
  end

  test "the route filter keeps only the quotes of that route, by a patch", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    view |> element("#route-engineer") |> render_click()

    assert_patch(view, ~p"/?route=engineer")
    assert has_element?(view, "#column-in_review a", "KQ-0148")
    refute has_element?(view, "#column-in_review a", "KQ-0147")
    assert has_element?(view, "#column-received p", "None on this route")
  end

  test "a card that reached its stage in the last ten seconds is washed when the board is drawn",
       %{conn: conn} do
    # Wolds Living's KQ-0149 was priced at 08:40, as the story's present.
    now(DateTime.add(@morning, 5))
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert has_element?(view, "#column-priced a.k-moved", "KQ-0149")
    assert has_element?(view, "#column-sent a.k-rise", "KQ-0136")

    now(DateTime.add(@morning, 60))
    {:ok, later, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    refute has_element?(later, "#column-priced a.k-moved", "KQ-0149")
  end

  test "each card opens its quote at its stage", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert view |> element("#column-sent a", "KQ-0136") |> render() =~
             ~s|href="/quotes/#{id("KQ-0136")}/send"|

    assert view |> element("#column-priced a", "KQ-0149") |> render() =~
             ~s|href="/quotes/#{id("KQ-0149")}"|
  end

  test "an engineer reads the pipeline, and is offered no new inquiry", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-tom", :engineer) |> live(~p"/")

    assert has_element?(view, "#column-in_review a", "KQ-0148")
    refute has_element?(view, "#new-inquiry")
    assert has_element?(view, "#person-menu", "Tom Hadley")
  end

  test "a person EHOS has no name for is shown by their role", %{conn: conn} do
    {:ok, view, _html} = conn |> signed_in("u-nobody", :estimator) |> live(~p"/")

    assert has_element?(view, "#person-menu b", "Estimator")
  end

  test "a person whose sign-in grants no reading is told the pipeline could not be read", %{
    conn: conn
  } do
    {:ok, view, _html} =
      conn |> signed_in("someone", ["kestrow-sales.quote_detail"]) |> live(~p"/")

    assert render(view) =~ "The pipeline could not be read"
  end

  test "an inquiry the reader could not read waits in Received, to be filled by hand", %{
    conn: conn
  } do
    Hammox.stub(KestrowSales.InquiryReaderMock, :read, fn _text, _on -> {:error, :unavailable} end)

    {:ok, _quote_id} =
      KestrowSales.Quoting.receive_inquiry(actor(), Ecto.UUID.generate(), %{
        "channel" => "email",
        "customer_name" => "Trentside Schools Trust",
        "raw_text" => "We need 16 new FD30 classroom doors."
      })

    drain()
    now(DateTime.add(DateTime.utc_now(), 60))

    {:ok, view, _html} = conn |> signed_in("u-ruth", :estimator) |> live(~p"/")

    assert view |> element("#column-received a", "Trentside Schools Trust") |> render() =~
             "Reader down, fill by hand"
  end

  defp id(reference) do
    {:ok, quotes} =
      KestrowSales.Quoting.pipeline(actor())

    Enum.find_value(quotes, &(&1.reference == reference && &1.quote_id))
  end

  defp actor do
    {:ok, actor} = EhosContract.Auth.Session.actor(session("reader", :estimator))
    actor
  end
end
