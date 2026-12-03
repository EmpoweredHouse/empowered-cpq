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
  - **KQ-0129's acceptance hands it over**, as every acceptance does: the contract publishes the
    order, and field service takes it from its inbox where the installation delivers events
    between applications. The load sends nothing to field service itself.
  - **It refuses an installation that holds quotes of its own**: the reference sequence would
    give the story's quotes other numbers. One that holds only the story's goes on.
  """

  alias KestrowSales.Demo

  @typedoc """
  Where sales is, a credential for each role, and how to wait for `/api` to read an inquiry.
  """
  @type config :: %{
          sales: String.t(),
          tokens: %{estimator: String.t(), engineer: String.t()},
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
         :ok <- steps(config, params, say) do
      get(config, :estimator, "kestrow-sales.pipeline", [])
      |> rows()
    end
  end

  defp steps(config, params, say) do
    Enum.reduce_while(Demo.steps(), :ok, fn step, :ok ->
      case take(step, config, params) do
        {:ok, said} ->
          say.(said)
          {:cont, :ok}

        {:error, reason} ->
          {:halt, {:error, {step.key, reason}}}
      end
    end)
  end

  defp take(%{key: key, read: received}, config, params) do
    quote_id = params[received]["quote_id"]

    with {:ok, quote} <- read(config, quote_id, @waits),
         do: {:ok, "#{key}: #{quote["reference"]} #{quote["status"]}"}
  end

  defp take(%{key: key, as: role, command: {name, fields}}, config, _params) do
    with :ok <- command(config, role, key, name, fields), do: {:ok, key}
  end

  # The quote once `/api` has read its inquiry, waiting for it as `wait` does.
  defp read(_config, _quote_id, 0), do: {:error, :not_read}

  defp read(config, quote_id, waits) do
    case get(config, :estimator, "kestrow-sales.quote_detail", quote_id: quote_id) do
      {:ok, %{"row" => %{"status" => status} = quote}} when status != "received" ->
        {:ok, quote}

      {:ok, _not_read} ->
        config.wait.()
        read(config, quote_id, waits - 1)

      refused ->
        refused
    end
  end

  defp command(config, role, key, name, fields) do
    with {:ok, token} <- token(config, role) do
      config.req
      |> Keyword.merge(
        url: config.sales <> "/api/commands/kestrow-sales." <> name,
        json: fields,
        auth: {:bearer, token},
        headers: [{"idempotency-key", "demo:" <> key}]
      )
      |> Req.post()
      |> answered()
    end
  end

  defp get(config, role, query, params) do
    with {:ok, token} <- token(config, role) do
      config.req
      |> Keyword.merge(
        url: config.sales <> "/api/queries/" <> query,
        params: params,
        auth: {:bearer, token}
      )
      |> Req.get()
      |> body()
    end
  end

  # A role's credential, never the others' in what a failure says.
  defp token(config, role) do
    case Map.fetch(config.tokens, role) do
      {:ok, token} when is_binary(token) -> {:ok, token}
      _none -> {:error, {:no_credential, role}}
    end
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

    with {:ok, rows} <- rows(get(config, :estimator, "kestrow-sales.pipeline", [])),
         do: only_ours(Enum.reject(rows, &(&1["quote_id"] in ours)))
  end

  defp only_ours([]), do: :ok
  defp only_ours(others), do: {:error, {:not_fresh, Enum.map(others, & &1["reference"])}}
end
