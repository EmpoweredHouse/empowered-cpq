defmodule KestrowSalesWeb.Pages do
  @moduledoc """
  What the page tests share: a browser signed in as each person the Sales design shows, through
  the real sign-in (`EhosContract.Auth.Testing`), the demonstration's data recorded through the
  commands (`KestrowSales.Seed`, profile `small`), and the clock fixed where a test says.
  """

  # Outside every boundary: a test's helper reaches what the test does.
  use Boundary, top_level?: true, check: [in: false, out: false]

  import EhosContract.Auth.Testing, only: [sign_in: 2]
  import Plug.Test, only: [init_test_session: 2]

  alias EhosContract.Auth.Session

  @estimator [
    "kestrow-sales.receive_inquiry",
    "kestrow-sales.inquiry_read",
    "kestrow-sales.correct_line",
    "kestrow-sales.request_information",
    "kestrow-sales.confirm_site_details",
    "kestrow-sales.record_installation_estimate",
    "kestrow-sales.send_quote",
    "kestrow-sales.record_customer_acceptance",
    "kestrow-sales.record_customer_decline",
    "kestrow-sales.record_handover",
    "kestrow-sales.pipeline",
    "kestrow-sales.quote_detail"
  ]

  @engineer [
    "kestrow-sales.approve_line",
    "kestrow-sales.reject_line",
    "kestrow-sales.pipeline",
    "kestrow-sales.quote_detail"
  ]

  @doc "The capabilities of the estimator's role, as the domain grants them."
  @spec estimator() :: [String.t()]
  def estimator, do: @estimator

  @doc "The capabilities of the engineer's role."
  @spec engineer() :: [String.t()]
  def engineer, do: @engineer

  @doc """
  `conn`, its browser signed in as `subject` with `capabilities`, or with a role's by name:
  `:estimator` or `:engineer`.
  """
  @spec signed_in(Plug.Conn.t(), String.t(), atom() | [String.t()]) :: Plug.Conn.t()
  def signed_in(conn, subject, :estimator), do: signed_in(conn, subject, @estimator)
  def signed_in(conn, subject, :engineer), do: signed_in(conn, subject, @engineer)

  def signed_in(conn, subject, capabilities) when is_list(capabilities),
    do: init_test_session(conn, %{Session.session_key() => sign_in(subject, capabilities)})

  @doc "The session map a page holds for `subject`, to call the context as they would."
  @spec session(String.t(), atom()) :: map()
  def session(subject, role),
    do: %{Session.session_key() => sign_in(subject, apply(__MODULE__, role, []))}

  @doc """
  The Sales design's pipeline, recorded through the commands as `KestrowSales.Seed` records it,
  with the clock fixed at `now`, where the seed places the story's 08:40 on 25 November, and the
  queues drained so each quote is read and routed. Field service's stand-in answers every order's
  progress.
  """
  @spec seeded(DateTime.t()) :: :ok
  def seeded(now \\ ~U[2026-11-25 08:40:00Z]) do
    KestrowSales.DataCase.drain()
    # The seed places the story's 08:40 at KestrowSales.Clock's now.
    now(now)
    KestrowSales.Seed.add("small", Application.fetch_env!(:kestrow_sales, KestrowSales.Seed))
    KestrowSales.DataCase.drain()
    Hammox.stub_with(KestrowSales.FieldServiceMock, KestrowSales.FieldServiceStub)
    :ok
  end

  @doc """
  Calder Vale's inquiry, as the presenter types it at the demonstration: the seed leaves it out,
  so it takes the next reference.
  """
  @spec calder_vale() :: String.t()
  def calder_vale, do: KestrowSales.Demo.typed_inquiry()

  @doc "Fixes `KestrowSales.Clock` at `now`, for the page and what it starts."
  @spec now(DateTime.t()) :: :ok
  def now(now) do
    Hammox.stub(KestrowSales.ClockMock, :now, fn -> now end)
    Hammox.stub(KestrowSales.ClockMock, :today, fn -> KestrowSales.Clock.date(now) end)
    :ok
  end

  @doc """
  The text of each element of the LiveView `view` that `selector` matches, a line break and any
  run of whitespace one space, as a browser shows it, to compare whole with `==`.
  """
  @spec texts(struct(), String.t()) :: [String.t()]
  def texts(view, selector) do
    view
    |> Phoenix.LiveViewTest.render()
    |> String.replace(~r{<br\s*/?>}, " ")
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.split() |> Enum.join(" ")))
  end
end
