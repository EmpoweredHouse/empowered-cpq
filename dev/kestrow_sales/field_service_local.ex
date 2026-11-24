defmodule KestrowSales.FieldServiceLocal do
  @moduledoc """
  Field service as development reaches it when `kestrow-field-service` runs on this computer in
  its own development mode: the same calls as `KestrowSales.FieldServiceImpl`, over HTTP, in
  `KestrowSales.FieldService.Wire`'s words, but with a credential field service signs itself.

  Nobody signs in through EHOS here, so the page's session holds no credential for field
  service. Field service's development mode signs one for a person of its own development
  directory at `/dev/credential`, with the token it printed when it started, as
  `mix kestrow_sales.load_demo` does: Ruth Ellison there, with the role
  `kestrow-field-service.sales_coordinator`, whoever is signed in here. `config/dev.exs` chooses
  this module when `KESTROW_FIELD_URL` is set, and gives it that address and
  `KESTROW_FIELD_DEV_TOKEN`. Compiled in development and tests alone, never in a release.
  """

  @behaviour KestrowSales.FieldService

  alias KestrowSales.FieldService.Wire

  # Field service's development directory names Ruth Ellison under an id of its own.
  @field_ruth "6f1c2a90-4e7b-4d21-8c3a-5e9d00000003"
  @actor "kestrow-field-service.sales_coordinator"
  @local ["localhost", "127.0.0.1", "::1"]

  @impl true
  def estimate_installation_window(_session, request) do
    with {:ok, response} <-
           call(:get, "queries/kestrow-field-service.estimate_installation_window",
             params: Wire.estimate_params(request)
           ),
         {:ok, body} <- Wire.answer(response) do
      Wire.estimate(body)
    end
  end

  @impl true
  def accept_order(_session, order) do
    with {:ok, response} <-
           call(:post, "commands/kestrow-field-service.accept_order", json: Wire.order(order)),
         {:ok, _receipt} <- Wire.answer(response),
         do: :ok
  end

  @impl true
  def order_status(_session, order_id) do
    with {:ok, response} <-
           call(:get, "queries/kestrow-field-service.order_status", params: [order_id: order_id]),
         {:ok, body} <- Wire.answer(response) do
      Wire.order_status(body)
    end
  end

  defp call(method, path, options) do
    address = address()

    with {:ok, token} <- credential(address) do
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

  # A credential lives ten minutes: one is signed for each call, as cheap as a page's renewal.
  defp credential(address) do
    case Req.post(address <> "/dev/credential",
           json: %{subject: @field_ruth, actors: [@actor], scopes: %{}},
           headers: [{"x-dev-sign-in-token", config()[:dev_token] || ""}],
           retry: false,
           redirect: false
         ) do
      {:ok, %Req.Response{status: 200, body: %{"credential" => credential}}} -> {:ok, credential}
      {:ok, %Req.Response{status: status}} when status in [401, 403] -> {:error, :refused}
      _no_answer -> {:error, :unavailable}
    end
  end

  # Credentials go to this computer alone.
  defp address do
    address = config() |> Keyword.fetch!(:url) |> String.trim_trailing("/")

    case URI.parse(address) do
      %URI{scheme: "http", host: host} when host in @local -> address
      _elsewhere -> raise ArgumentError, "KESTROW_FIELD_URL must be http:// on this computer"
    end
  end

  defp config, do: Application.get_env(:kestrow_sales, __MODULE__, [])

  defp reached({:ok, %Req.Response{status: status, body: body}}), do: {:ok, {status, body}}
  defp reached({:error, _transport}), do: {:error, :unavailable}
end
