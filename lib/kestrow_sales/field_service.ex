defmodule KestrowSales.FieldService do
  @moduledoc """
  Kestrow's field service, the application `kestrow-field-service`, called as the person signed
  in: the domain's external `field_service`. Its capabilities are those of its actor
  `sales_coordinator`, which an estimator holds there.

  Sales asks it for an installation estimate before a quote is sent, and reads an order's
  progress from it, by sales' own order id, when someone asks: sales keeps no copy of that
  progress, nor field service's number of the order. No application on EHOS can call another as
  itself yet, so every call is a person's, from a page, and none is an effect.

  An accepted quote reaches field service by no call: the quoting contract publishes it as the
  event `kestrow-sales.order_handed_over.v1`, and field service takes it from its inbox
  (`KestrowSales.Contracts.Quoting`). Until it has, `order_status/2` answers
  `{:error, :not_found}`.

  Dates are `Date`s; the request's lists keep the order sales gives them.
  """

  @typedoc "The signed-in person's session, as a page holds it, which the credential comes from."
  @type session :: map()

  @type estimate_request :: %{
          required_qualifications: [String.t()],
          install_hours: non_neg_integer(),
          parts_lead_days: non_neg_integer(),
          requested_from: Date.t(),
          postcode: String.t()
        }

  @type estimate :: %{
          earliest_start: Date.t(),
          estimated_end: Date.t(),
          limited_by: :parts | :crew,
          qualified_installers: non_neg_integer()
        }

  @typedoc """
  An order's progress: field service's number of the order (`KO-NNNN`), the furthest `stage`
  reached and the `status` it stands in, the window a planner confirmed or proposed, and who
  confirmed it (`confirmed_by`: their EHOS id, and their name when EHOS's people give one; `nil`
  where field service names nobody, as for its sample data), the kit, the `crew` booked for the
  confirmed window, by name, and in `reached` when each stage was first reached.
  """
  @type order_status :: %{
          order_reference: String.t() | nil,
          stage: String.t(),
          status: String.t() | nil,
          confirmed_from: Date.t() | nil,
          confirmed_to: Date.t() | nil,
          confirmed_by: %{id: String.t(), name: String.t() | nil} | nil,
          proposed_from: Date.t() | nil,
          proposed_to: Date.t() | nil,
          kit_status: String.t() | nil,
          kit_ready_by: Date.t() | nil,
          crew_assigned: boolean(),
          crew: [String.t()],
          reached: %{String.t() => String.t()}
        }

  @typedoc """
  Why a call failed: `:refused`, EHOS gives the person no credential there; `:signed_out`;
  `:ehos_unavailable`, EHOS could not give a credential now; `:unavailable`, field service did
  not answer or failed (a 5xx), the one failure recorded as its outage; `:no_crew_free`, no
  qualified crew is free within a year; `{:rejected, invariant}` and `{:invalid, fields}`, field
  service refused the call; `{:unexpected, status}` and `{:unexpected, :answer}`, an answer
  sales does not understand.
  """
  @type failure ::
          :refused
          | :signed_out
          | :ehos_unavailable
          | :unavailable
          | :no_crew_free
          | {:rejected, String.t()}
          | {:invalid, map()}
          | {:unexpected, non_neg_integer() | :answer}

  @doc """
  Asks field service when an installation needing `request` could start and end, unconfirmed.
  Answers its estimate; `{:error, :no_crew_free}` when no crew qualified for it is free within a
  year, or why else it could not.
  """
  @callback estimate_installation_window(session(), estimate_request()) ::
              {:ok, estimate()} | {:error, failure()}

  @doc "The progress of the order `order_id`, or `{:error, :not_found}` when field service has none."
  @callback order_status(session(), order_id :: String.t()) ::
              {:ok, order_status()} | {:error, failure() | :not_found}

  @impl_module Application.compile_env!(:kestrow_sales, [__MODULE__, :impl])

  @doc "The implementation `config/*.exs` chose."
  @spec current() :: module()
  def current, do: @impl_module
end

defmodule KestrowSales.FieldServiceImpl do
  @moduledoc """
  Calls field service over HTTP, at the address EHOS gives for `kestrow-field-service` among the
  applications the pages sign in to (`sign_in: applications:` in `ehos.yaml`), with the person's
  credential for it (`EhosContract.Auth.Session.credential/3`). The credential stays on the
  server. What goes over the wire is `KestrowSales.FieldService.Wire`'s.
  """

  @behaviour KestrowSales.FieldService

  alias EhosContract.Auth.{Session, SignIn}
  alias KestrowSales.FieldService.Wire

  @application "kestrow-field-service"

  @impl true
  def estimate_installation_window(session, request) do
    with {:ok, response} <-
           call(session, :get, "queries/kestrow-field-service.estimate_installation_window",
             params: Wire.estimate_params(request)
           ),
         {:ok, body} <- Wire.answer(response) do
      Wire.estimate(body)
    end
  end

  @impl true
  def order_status(session, order_id) do
    with {:ok, response} <-
           call(session, :get, "queries/kestrow-field-service.order_status",
             params: [order_id: order_id]
           ),
         {:ok, body} <- Wire.answer(response) do
      Wire.order_status(body)
    end
  end

  defp call(session, method, path, options) do
    with {:ok, token} <- credential(session) do
      address =
        SignIn.config().applications |> Map.fetch!(@application) |> String.trim_trailing("/")

      # A person waits on a page for the answer: shorter than Req's 30 seconds to connect and
      # 15 to each read.
      [
        method: method,
        url: "#{address}/api/#{path}",
        auth: {:bearer, token},
        retry: false,
        connect_options: [timeout: 5_000],
        receive_timeout: 10_000
      ]
      |> Keyword.merge(options)
      |> Req.request()
      |> reached()
    end
  end

  defp credential(session) do
    case Session.credential(session, @application) do
      {:ok, token} -> {:ok, token}
      {:error, refusal} -> {:error, Wire.credential_refusal(refusal)}
    end
  end

  defp reached({:ok, %Req.Response{status: status, body: body}}), do: {:ok, {status, body}}
  defp reached({:error, _transport}), do: {:error, :unavailable}
end

defmodule KestrowSales.FieldService.Wire do
  @moduledoc """
  What goes to field service and comes back, as its `EhosContract.Plug` writes it: a query's
  `row`, a refusal's `rejected` or `invalid`. Kept apart from the HTTP call so it can be tested
  without one.
  """

  @doc "A request for an estimate, as the query's parameters."
  @spec estimate_params(KestrowSales.FieldService.estimate_request()) :: keyword()
  def estimate_params(request) do
    [
      required_qualifications: Enum.join(request.required_qualifications, ","),
      install_hours: request.install_hours,
      parts_lead_days: request.parts_lead_days,
      requested_from: Date.to_iso8601(request.requested_from),
      postcode: request.postcode
    ]
  end

  @doc """
  Why the person has no credential for field service: refused it, signed out, or EHOS could not
  give one now, which is no outage of field service.
  """
  @spec credential_refusal(atom()) :: :refused | :signed_out | :ehos_unavailable
  def credential_refusal(refusal) when refusal in [:refused, :signed_out], do: refusal
  def credential_refusal(_ehos_busy_or_down), do: :ehos_unavailable

  @doc "What an answer of field service means: its body when it took the call, or why not."
  @spec answer({non_neg_integer(), term()}) ::
          {:ok, map()} | {:error, KestrowSales.FieldService.failure()}
  def answer({200, body}) when is_map(body), do: {:ok, body}
  def answer({422, %{"rejected" => invariant}}), do: {:error, {:rejected, invariant}}
  def answer({422, %{"invalid" => fields}}), do: {:error, {:invalid, fields}}
  def answer({status, _body}) when status in [401, 403], do: {:error, :refused}
  def answer({status, _body}) when status >= 500, do: {:error, :unavailable}
  def answer({status, _body}), do: {:error, {:unexpected, status}}

  @doc """
  The estimate a query answered, in its one row: `{:error, :no_crew_free}` when the row has no
  start, no qualified crew being free within a year.
  """
  @spec estimate(map()) ::
          {:ok, KestrowSales.FieldService.estimate()}
          | {:error, :no_crew_free | {:unexpected, :answer}}
  def estimate(body) do
    case row(body) do
      %{"earliest_start" => nil} -> {:error, :no_crew_free}
      %{} = row -> estimated(row)
      _no_row -> {:error, {:unexpected, :answer}}
    end
  end

  @doc "An order's progress, from the query's one row."
  @spec order_status(map()) ::
          {:ok, KestrowSales.FieldService.order_status()}
          | {:error, :not_found | {:unexpected, :answer}}
  def order_status(body) do
    case row(body) do
      nil -> {:error, :not_found}
      %{} = row -> progress(row)
      :malformed -> {:error, {:unexpected, :answer}}
    end
  end

  defp estimated(row) do
    with {:ok, start} <- date(row["earliest_start"]),
         {:ok, finish} <- date(row["estimated_end"]) do
      {:ok,
       %{
         earliest_start: start,
         estimated_end: finish,
         limited_by: limited_by(row["limited_by"]),
         qualified_installers: row["qualified_installers"] || 0
       }}
    end
  end

  defp progress(row) do
    with {:ok, confirmed_from} <- optional_date(row["confirmed_from"]),
         {:ok, confirmed_to} <- optional_date(row["confirmed_to"]),
         {:ok, proposed_from} <- optional_date(row["proposed_from"]),
         {:ok, proposed_to} <- optional_date(row["proposed_to"]),
         {:ok, kit_ready_by} <- optional_date(row["kit_ready_by"]) do
      {:ok,
       %{
         order_reference: order_reference(row["order_reference"]),
         stage: row["stage"],
         status: row["status"],
         confirmed_from: confirmed_from,
         confirmed_to: confirmed_to,
         confirmed_by: confirmed_by(row["window_confirmed_by"], row["window_confirmed_by_name"]),
         proposed_from: proposed_from,
         proposed_to: proposed_to,
         kit_status: row["kit_status"],
         kit_ready_by: kit_ready_by,
         crew_assigned: row["crew_assigned"] == true,
         crew: crew(row["crew"], confirmed_from, confirmed_to),
         reached: reached(row)
       }}
    end
  end

  # Who confirmed the window: the person field service names by id, with the name EHOS gave it
  # when the order was read, if any.
  defp confirmed_by(id, name) when is_binary(id) and id != "",
    do: %{id: id, name: if(is_binary(name) and name != "", do: name)}

  defp confirmed_by(_id, _name), do: nil

  # The installers booked for the confirmed window, by name: a crew member booked for a window
  # rescheduled since stays in field service's row until it releases them.
  defp crew(crew, %Date{} = confirmed_from, %Date{} = confirmed_to) when is_list(crew) do
    {from, to} = {Date.to_iso8601(confirmed_from), Date.to_iso8601(confirmed_to)}

    for %{"name" => name, "window_from" => ^from, "window_to" => ^to} when is_binary(name) <- crew,
        do: name
  end

  defp crew(_crew, _no_from, _no_to), do: []

  # The order's number, kept only when it is one word (`code`), as the page shows it.
  defp order_reference(reference) when is_binary(reference),
    do: if(KestrowSales.Values.Code.one_word(reference), do: reference)

  defp order_reference(_none), do: nil

  # When each stage was first reached: every field named `<stage>_at` that holds a timestamp.
  defp reached(row),
    do: for({key, at} <- row, String.ends_with?(key, "_at"), at != nil, into: %{}, do: {key, at})

  defp row(%{"row" => row}) when is_map(row) or is_nil(row), do: row
  defp row(_body), do: :malformed

  defp limited_by("parts"), do: :parts
  defp limited_by(_crew), do: :crew

  defp optional_date(nil), do: {:ok, nil}
  defp optional_date(iso), do: date(iso)

  defp date(iso) when is_binary(iso) do
    case Date.from_iso8601(iso) do
      {:ok, date} -> {:ok, date}
      {:error, _format} -> {:error, {:unexpected, :answer}}
    end
  end

  defp date(_not_a_date), do: {:error, {:unexpected, :answer}}
end
