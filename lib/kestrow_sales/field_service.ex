defmodule KestrowSales.FieldService do
  @moduledoc """
  Kestrow's field service, the application `kestrow-field-service`, called as the person signed
  in: the domain's external `field_service`. Its capabilities are those of its actor
  `sales_coordinator`, which an estimator holds there.

  Sales asks it for an installation estimate before a quote is sent, hands it an accepted quote
  as an order, and reads an order's progress from it when someone asks: sales keeps no copy of
  that progress. No application on EHOS can call another as itself yet, so every call is a
  person's, from a page, and none is an effect.

  Dates are `Date`s; the request's and the order's lists keep the order sales gives them.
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

  @typedoc "A component of one unit of a line: `quantity` is per unit, as `install_minutes_per_unit` is."
  @type component :: %{
          sku: String.t(),
          label: String.t(),
          quantity: pos_integer(),
          lead_days: non_neg_integer()
        }

  @type order_line :: %{
          line_id: String.t(),
          product_label: String.t(),
          configuration: %{String.t() => String.t()},
          quantity: pos_integer(),
          components: [component()],
          required_qualifications: [String.t()],
          install_minutes_per_unit: non_neg_integer()
        }

  @type order :: %{
          order_id: String.t(),
          quote_reference: String.t(),
          customer_name: String.t(),
          site_address: String.t(),
          postcode: String.t(),
          requested_from: Date.t(),
          requested_to: Date.t(),
          lines: [order_line()]
        }

  @typedoc "An order's progress: `reached` holds when each stage it reached was reached."
  @type order_status :: %{
          stage: String.t(),
          confirmed_from: Date.t() | nil,
          confirmed_to: Date.t() | nil,
          kit_status: String.t() | nil,
          crew_assigned: boolean(),
          reached: %{String.t() => String.t()}
        }

  @typedoc """
  Why a call failed: `:refused`, EHOS gives the person no credential there; `:signed_out`;
  `:unavailable`, field service or EHOS cannot be reached; `{:rejected, invariant}` and
  `{:invalid, fields}`, field service refused the call.
  """
  @type failure ::
          :refused
          | :signed_out
          | :unavailable
          | {:rejected, String.t()}
          | {:invalid, map()}

  @doc """
  Asks field service when an installation needing `request` could start and end, unconfirmed.
  Answers its estimate, or why it could not.
  """
  @callback estimate_installation_window(session(), estimate_request()) ::
              {:ok, estimate()} | {:error, failure()}

  @doc """
  Hands `order` to field service. Its `order_id` is the order's for good: the same id again is
  the same order, so a retry after a failure is safe. Answers `:ok` once field service took it.
  """
  @callback accept_order(session(), order()) :: :ok | {:error, failure()}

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
  credential for it (`EhOsContract.Auth.Session.credential/3`). The credential stays on the
  server. What goes over the wire is `KestrowSales.FieldService.Wire`'s.
  """

  @behaviour KestrowSales.FieldService

  alias EhOsContract.Auth.{Session, SignIn}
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
  def accept_order(session, order) do
    with {:ok, response} <-
           call(session, :post, "commands/kestrow-field-service.accept_order",
             json: Wire.order(order)
           ),
         {:ok, _receipt} <- Wire.answer(response),
         do: :ok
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

      [method: method, url: "#{address}/api/#{path}", auth: {:bearer, token}, retry: false]
      |> Keyword.merge(options)
      |> Req.request()
      |> reached()
    end
  end

  defp credential(session) do
    case Session.credential(session, @application) do
      {:ok, token} -> {:ok, token}
      {:error, refusal} when refusal in [:refused, :signed_out] -> {:error, refusal}
      {:error, _ehos_busy_or_down} -> {:error, :unavailable}
    end
  end

  defp reached({:ok, %Req.Response{status: status, body: body}}), do: {:ok, {status, body}}
  defp reached({:error, _transport}), do: {:error, :unavailable}
end

defmodule KestrowSales.FieldService.Wire do
  @moduledoc """
  What goes to field service and comes back, as its `EhOsContract.Plug` writes it: a query's
  `row` or `rows`, a command's receipt, a refusal's `rejected` or `invalid`. Kept apart from the
  HTTP call so it can be tested without one.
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

  @doc "An order, as the command's body."
  @spec order(KestrowSales.FieldService.order()) :: map()
  def order(order) do
    %{
      order
      | requested_from: Date.to_iso8601(order.requested_from),
        requested_to: Date.to_iso8601(order.requested_to)
    }
  end

  @doc "What an answer of field service means: its body when it took the call, or why not."
  @spec answer({non_neg_integer(), term()}) ::
          {:ok, map()} | {:error, KestrowSales.FieldService.failure()}
  def answer({200, body}) when is_map(body), do: {:ok, body}
  def answer({422, %{"rejected" => invariant}}), do: {:error, {:rejected, invariant}}
  def answer({422, %{"invalid" => fields}}), do: {:error, {:invalid, fields}}
  def answer({status, _body}) when status in [401, 403], do: {:error, :refused}
  def answer({_status, _body}), do: {:error, :unavailable}

  @doc "The estimate a query answered, in its one row."
  @spec estimate(map()) :: {:ok, KestrowSales.FieldService.estimate()} | {:error, :unavailable}
  def estimate(body) do
    case row(body) do
      %{"earliest_start" => start, "estimated_end" => finish} = row ->
        {:ok,
         %{
           earliest_start: Date.from_iso8601!(start),
           estimated_end: Date.from_iso8601!(finish),
           limited_by: limited_by(row["limited_by"]),
           qualified_installers: row["qualified_installers"] || 0
         }}

      _no_estimate ->
        {:error, :unavailable}
    end
  end

  @doc "An order's progress, from the query's one row."
  @spec order_status(map()) ::
          {:ok, KestrowSales.FieldService.order_status()} | {:error, :not_found}
  def order_status(body) do
    case row(body) do
      nil ->
        {:error, :not_found}

      row ->
        {:ok,
         %{
           stage: row["stage"],
           confirmed_from: date(row["confirmed_from"]),
           confirmed_to: date(row["confirmed_to"]),
           kit_status: row["kit_status"],
           crew_assigned: row["crew_assigned"] == true,
           reached: reached(row)
         }}
    end
  end

  # A timestamp for each stage reached: every field named `<stage>_at` that holds one.
  defp reached(row),
    do: for({key, at} <- row, String.ends_with?(key, "_at"), at != nil, into: %{}, do: {key, at})

  defp row(%{"row" => row}), do: row
  defp row(%{"rows" => [row | _]}), do: row
  defp row(_body), do: nil

  defp limited_by("parts"), do: :parts
  defp limited_by(_crew), do: :crew

  defp date(nil), do: nil
  defp date(iso), do: Date.from_iso8601!(iso)
end
