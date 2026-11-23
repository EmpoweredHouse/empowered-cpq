defmodule KestrowSales.DemoLoad do
  @moduledoc """
  Loads the Sales design's demonstration (`KestrowSales.Demo`) into an installation through its
  `/api`, as the people the story names, in the story's order: where seeds never run, production
  included. `mix kestrow_sales.load_demo` runs it. Compiled in development and tests alone
  (`elixirc_paths/1` in `mix.exs`), so no release holds it.

  - **Each step is sent as its role's person**, with the credential `config` gives for the role,
    under the idempotency key `demo:<step>`: a load sent again after a failure answers what it
    sent already as duplicates and goes on from the first step it did not send.
  - **A reading is `/api`'s own**: the effect `read_inquiry` reads each inquiry received, and the
    load waits until the quote is read before its next step.
  - **A handover goes through field service**, as `KestrowSales.Quoting.hand_over/3` sends it: the
    order to field service's `accept_order`, its number read back from `order_status`, then
    `record_handover` with that number. An order field service holds already, as its own
    demonstration's load takes KO-0091, is not sent again: its number is read and recorded.
  - **The people are named by the subjects of their credentials**: the person whose credential is
    the estimator's is named Ruth Ellison, the engineer's Tom Hadley.
  - **It refuses an installation that holds quotes of its own**: the reference sequence would
    give the story's quotes other numbers. One that holds only the story's goes on.
  """

  alias KestrowSales.Demo
  alias KestrowSales.FieldService.Wire
  alias KestrowSales.Quoting

  @typedoc """
  Where the applications are, a credential for each role, `field` being the estimator's for
  field service, and how to wait for `/api` to read an inquiry.
  """
  @type config :: %{
          sales: String.t(),
          field: String.t(),
          tokens: %{
            estimator: String.t(),
            engineer: String.t(),
            administrator: String.t(),
            field: String.t()
          },
          req: keyword(),
          wait: (-> term())
        }

  # How long a reading may take: 120 waits.
  @waits 120

  @doc """
  Sends every step, saying each with `say`, and answers the pipeline it leaves; or the first
  step `/api` refused, with what it answered.
  """
  @spec run(config(), (String.t() -> term())) :: {:ok, [map()]} | {:error, term()}
  def run(config, say \\ &IO.puts/1) do
    params =
      for %{command: {_name, params}, key: key} <- Demo.steps(), into: %{}, do: {key, params}

    with :ok <- fresh(config),
         {:ok, ids} <- people(config),
         :ok <- steps(config, params, ids, say) do
      get(config, :sales, :estimator, "kestrow-sales.pipeline", [])
      |> rows()
    end
  end

  defp steps(config, params, ids, say) do
    Enum.reduce_while(Demo.steps(), :ok, fn step, :ok ->
      case take(step, config, params, ids) do
        {:ok, said} ->
          say.(said)
          {:cont, :ok}

        {:error, reason} ->
          {:halt, {:error, {step.key, reason}}}
      end
    end)
  end

  defp take(%{key: key, read: received}, config, params, _ids) do
    quote_id = params[received]["quote_id"]

    with {:ok, quote} <- read(config, quote_id, @waits),
         do: {:ok, "#{key}: #{quote["reference"]} #{quote["status"]}"}
  end

  defp take(%{key: key, command: {"record_handover", fields}}, config, _params, _ids),
    do: hand_over(config, key, fields)

  defp take(%{key: key, as: :administrator, command: {"name_person", fields}}, config, _p, ids) do
    fields = Map.put(fields, "person_id", Map.fetch!(ids, fields["person_id"]))
    with :ok <- command(config, :administrator, key, "name_person", fields), do: {:ok, key}
  end

  defp take(%{key: key, as: role, command: {name, fields}}, config, _params, _ids) do
    with :ok <- command(config, role, key, name, fields), do: {:ok, key}
  end

  # The quote once `/api` has read its inquiry, waiting for it as `wait` does.
  defp read(_config, _quote_id, 0), do: {:error, :not_read}

  defp read(config, quote_id, waits) do
    case get(config, :sales, :estimator, "kestrow-sales.quote_detail", quote_id: quote_id) do
      {:ok, %{"row" => %{"status" => status} = quote}} when status != "received" ->
        {:ok, quote}

      {:ok, _not_read} ->
        config.wait.()
        read(config, quote_id, waits - 1)

      refused ->
        refused
    end
  end

  defp hand_over(config, key, fields) do
    with {:ok, %{"row" => quote}} <-
           get(config, :sales, :estimator, "kestrow-sales.quote_detail",
             quote_id: fields["quote_id"]
           ),
         {:ok, number} <- taken(config, quote, fields["order_id"]),
         :ok <-
           command(config, :estimator, key, "record_handover", %{
             fields
             | "order_reference" => number
           }) do
      {:ok, "#{key}: #{quote["reference"]} handed over as #{number}"}
    end
  end

  # The order's number, once field service holds the order: sent first when it does not.
  defp taken(config, quote, order_id) do
    case order_status(config, order_id) do
      {:ok, %{"row" => nil}} ->
        with :ok <- accept_order(config, quote), do: number(order_status(config, order_id))

      held ->
        number(held)
    end
  end

  defp order_status(config, order_id),
    do: get(config, :field, :field, "kestrow-field-service.order_status", order_id: order_id)

  defp number({:ok, %{"row" => %{"order_reference" => number}}}), do: {:ok, number}
  defp number({:ok, _no_number}), do: {:error, :no_order_number}
  defp number(refused), do: refused

  # Field service takes the same order under its id once, and answers a second send as taken; so
  # no idempotency key, under which it would answer an order changed since as taken too.
  defp accept_order(config, quote) do
    order = quote |> atoms() |> dated() |> Quoting.order() |> Wire.order()
    url = config.field <> "/api/commands/kestrow-field-service.accept_order"

    config.req
    |> Keyword.merge(url: url, json: order, auth: {:bearer, config.tokens.field})
    |> Req.post()
    |> answered()
  end

  defp command(config, role, key, name, fields) do
    config.req
    |> Keyword.merge(
      url: config.sales <> "/api/commands/kestrow-sales." <> name,
      json: fields,
      auth: {:bearer, Map.fetch!(config.tokens, role)},
      headers: [{"idempotency-key", "demo:" <> key}]
    )
    |> Req.post()
    |> answered()
  end

  defp get(config, application, role, query, params) do
    config.req
    |> Keyword.merge(
      url: Map.fetch!(config, application) <> "/api/queries/" <> query,
      params: params,
      auth: {:bearer, Map.fetch!(config.tokens, role)}
    )
    |> Req.get()
    |> body()
  end

  defp answered({:ok, %Req.Response{status: 200}}), do: :ok
  defp answered(refused), do: body(refused)

  defp body({:ok, %Req.Response{status: 200, body: body}}), do: {:ok, body}
  defp body({:ok, %Req.Response{status: status, body: body}}), do: {:error, {status, body}}
  defp body({:error, exception}), do: {:error, Exception.message(exception)}

  defp rows({:ok, %{"rows" => rows}}), do: {:ok, Enum.sort_by(rows, & &1["reference"])}
  defp rows(refused), do: refused

  defp fresh(config) do
    ours = for %{command: {"receive_inquiry", fields}} <- Demo.steps(), do: fields["quote_id"]

    with {:ok, rows} <- rows(get(config, :sales, :estimator, "kestrow-sales.pipeline", [])) do
      case Enum.reject(rows, &(&1["quote_id"] in ours)) do
        [] -> :ok
        others -> {:error, {:not_fresh, Enum.map(others, & &1["reference"])}}
      end
    end
  end

  # The story's person ids, each as the subject of the credential of the role it plays.
  defp people(config) do
    [ruth, tom] = Enum.sort(Map.keys(Demo.people()))

    with {:ok, estimator} <- subject(config.tokens.estimator),
         {:ok, engineer} <- subject(config.tokens.engineer),
         do: {:ok, %{ruth => estimator, tom => engineer}}
  end

  # A credential's subject, read from its claims, which `/api` checks when it is sent.
  defp subject(token) do
    with [_header, claims, _signature] <- String.split(token, "."),
         {:ok, json} <- Base.url_decode64(claims, padding: false),
         {:ok, %{"sub" => subject}} <- Jason.decode(json) do
      {:ok, subject}
    else
      _unreadable -> {:error, :credential_without_subject}
    end
  end

  # A quote as `/api` writes it, with the keys `KestrowSales.Quoting.order/1` reads.
  defp atoms(map) when is_map(map),
    do: Map.new(map, fn {key, value} -> {String.to_existing_atom(key), atoms(value)} end)

  defp atoms(list) when is_list(list), do: Enum.map(list, &atoms/1)
  defp atoms(value), do: value

  defp dated(quote),
    do: %{
      quote
      | requested_from: Date.from_iso8601!(quote.requested_from),
        requested_to: Date.from_iso8601!(quote.requested_to)
    }
end
