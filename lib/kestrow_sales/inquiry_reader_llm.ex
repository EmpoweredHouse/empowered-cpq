defmodule KestrowSales.InquiryReaderLLM do
  @moduledoc """
  Reads an inquiry with Claude, Anthropic's language model, through its Messages API, and with
  the phrase reader, `KestrowSales.InquiryReaderImpl`, wherever Claude gives no reading.

  Claude Opus 5.5 is asked to fill the form and nothing more (`KestrowSales.InquiryReaderLLM.Prompt`):
  the instructions and the whole catalogue, cached, then the inquiry and the day it arrived. Its
  answer is JSON held to a schema built from the catalogue (structured outputs), and checked again
  against the catalogue and the reading `KestrowSales.InquiryReader` promises
  (`KestrowSales.InquiryReaderLLM.Answer`).

  **Without a key** (`ANTHROPIC_API_KEY`, which `config/runtime.exs` reads) it reads with phrases,
  as the application did before it, and calls nothing outside.

  **When Claude gives no reading**, the phrase reader reads at once, in the same job: the call
  timed out or failed, Anthropic answered 429, a 5xx or any other error, Claude refused or ran
  out of tokens, or its answer held no line of the catalogue. So an inquiry is always read. A
  failure is logged by its kind. An answer is not asked for again. `docs/quoting.md`,
  "Decisions", says why, and what the inquiry page shows meanwhile.

  The inquiry is the customer's words, their names among them, and it is sent to Anthropic. The
  log holds the reading's model, time and token counts, never the prompt or the answer.

  Anthropic is reached through the application's egress proxy where EHOS gives one
  (`EhOsContract.Auth.Egress`, `needs.egress` in `ehos.yaml`), without redirects or Req's
  retries, within a deadline for the whole call.
  """

  @behaviour KestrowSales.InquiryReader

  require Logger

  alias KestrowSales.{InquiryReader, InquiryReaderImpl}
  alias KestrowSales.InquiryReaderLLM.{Answer, Prompt}

  @model "claude-opus-5-5"
  @url "https://api.anthropic.com/v1/messages"
  @api_version "2026-10-21"
  # A request Claude declines is run again on the model Anthropic names for its kind of refusal.
  @betas "server-side-fallback-2026-07-01"
  # Filling a form takes little thought, and a person waits for the reading on the inquiry page.
  @effort "low"
  @max_tokens 16_000
  # The inquiry page shows the reader unavailable 15 seconds after an inquiry arrives.
  @deadline 12_000

  @typedoc """
  How to call Claude: its key, the deadline for the whole call in milliseconds, and options for
  Req, which a test gives its stub with.
  """
  @type option :: {:api_key, String.t() | nil} | {:deadline, pos_integer()} | {:req, keyword()}

  @typedoc """
  Why Claude gave no reading. A status Anthropic answered comes with its error's `type` and
  `message`, where it gave them as text.
  """
  @type failure ::
          :no_key
          | :timeout
          | :unreachable
          | {:raised, module() | :exit | :throw}
          | {:status, pos_integer(), %{optional(String.t()) => String.t()}}
          | :refusal
          | :max_tokens
          | :not_json
          | :no_line

  @typedoc """
  How a reading went: the model that answered, which a refusal may change, the milliseconds the
  call took, the tokens it used, and Anthropic's whole answer.
  """
  @type report :: %{
          model: String.t() | nil,
          milliseconds: non_neg_integer(),
          usage: %{
            input: non_neg_integer(),
            cache_read: non_neg_integer(),
            cache_write: non_neg_integer(),
            output: non_neg_integer()
          },
          body: map()
        }

  @impl true
  def read(text, received_on), do: read(text, received_on, configured())

  @doc """
  Reads as `read/2` does, calling Claude as `options` say: with Claude where it gives a reading,
  and with phrases where it does not.
  """
  @spec read(String.t(), Date.t(), [option()]) :: {:ok, InquiryReader.reading()}
  def read(text, received_on, options) do
    case ask(text, received_on, options) do
      {:ok, reading, report} ->
        Logger.info(read_by(report))
        {:ok, reading}

      {:error, :no_key} ->
        InquiryReaderImpl.read(text, received_on)

      {:error, failure} ->
        Logger.log(level(failure), "Claude read no inquiry (#{kind(failure)}): read by phrases")
        InquiryReaderImpl.read(text, received_on)
    end
  end

  @doc """
  Asks Claude to read `text`, received on `received_on`: its reading and how it went, or why it
  gave none. Never falls back.
  """
  @spec ask(String.t(), Date.t(), [option()]) ::
          {:ok, InquiryReader.reading(), report()} | {:error, failure()}
  def ask(text, received_on, options) do
    with {:ok, key} <- key(options[:api_key]),
         {:ok, body, milliseconds} <- call(request(text, received_on, key, options), options),
         {:ok, answer} <- answer(body),
         {:ok, reading} <- Answer.reading(answer, text) do
      {:ok, reading, report(body, milliseconds)}
    end
  end

  defp configured, do: Application.get_env(:kestrow_sales, __MODULE__, [])

  defp key(key) when is_binary(key) and key != "", do: {:ok, key}
  defp key(_key), do: {:error, :no_key}

  defp request(text, received_on, key, options) do
    [
      url: @url,
      headers: [
        {"x-api-key", key},
        {"anthropic-version", @api_version},
        {"anthropic-beta", @betas}
      ],
      json: %{
        model: @model,
        max_tokens: @max_tokens,
        fallbacks: "default",
        output_config: %{
          effort: @effort,
          format: %{type: "json_schema", schema: Prompt.schema()}
        },
        system: [%{type: "text", text: Prompt.system(), cache_control: %{type: "ephemeral"}}],
        messages: [%{role: "user", content: Prompt.inquiry(text, received_on)}]
      },
      receive_timeout: deadline(options),
      redirect: false,
      retry: false,
      # Decoded once the status is known: Req decodes first, and a body that does not decode
      # would hide a refused key's 401.
      decode_body: false
    ]
    |> Keyword.merge(Keyword.get(options, :req, []))
    |> Req.new()
    |> EhOsContract.Auth.Egress.attach()
  end

  # The whole call, its connection through the proxy included, within the deadline: Req's
  # `receive_timeout` bounds each wait for data, not the call.
  defp call(request, options) do
    started = System.monotonic_time(:millisecond)
    task = Task.async(fn -> post(request) end)
    result = Task.yield(task, deadline(options)) || Task.shutdown(task, :brutal_kill)
    outcome(result, System.monotonic_time(:millisecond) - started)
  end

  defp outcome({:ok, {:ok, %Req.Response{status: 200, body: body}}}, milliseconds),
    do: decoded(Jason.decode(body), milliseconds)

  defp outcome({:ok, {:ok, %Req.Response{status: status, body: body}}}, _ms),
    do: {:error, {:status, status, error(body)}}

  defp outcome({:ok, {:error, %Req.TransportError{reason: :timeout}}}, _ms),
    do: {:error, :timeout}

  defp outcome({:ok, {:error, {:raised, _what} = raised}}, _ms), do: {:error, raised}
  defp outcome({:ok, {:error, _exception}}, _ms), do: {:error, :unreachable}
  defp outcome({:exit, _reason}, _ms), do: {:error, :unreachable}
  defp outcome(nil, _ms), do: {:error, :timeout}

  defp decoded({:ok, %{} = body}, milliseconds), do: {:ok, body, milliseconds}
  defp decoded(_not_an_object, _milliseconds), do: {:error, :not_json}

  # Anthropic's error, `{"type": "error", "error": {"type": …, "message": …}}`: its type and its
  # message, where it gave them as text.
  defp error(body) do
    case Jason.decode(body) do
      {:ok, %{"error" => %{} = error}} ->
        for {key, text} <- Map.take(error, ["type", "message"]),
            is_binary(text),
            into: %{},
            do: {key, text}

      _no_error ->
        %{}
    end
  end

  # Whatever raises, exits or throws inside Req is a failure of the call, named by what it was: a
  # task that crashed would leave its caller an exit, which the effect's job, trapping exits,
  # fails on after the reading is recorded, and runs again. Its message is left out, as a value
  # may be in it.
  defp post(request) do
    Req.post(request)
  rescue
    exception -> {:error, {:raised, exception.__struct__}}
  catch
    kind, _reason -> {:error, {:raised, kind}}
  end

  defp deadline(options), do: Keyword.get(options, :deadline, @deadline)

  defp answer(%{"stop_reason" => "refusal"}), do: {:error, :refusal}
  defp answer(%{"stop_reason" => "max_tokens"}), do: {:error, :max_tokens}

  # The text of the answer, after the last model that declined it, where one did.
  defp answer(%{"content" => content}) when is_list(content) do
    json =
      for %{"type" => "text", "text" => text} when is_binary(text) <- answered(content),
          into: "",
          do: text

    case Jason.decode(json) do
      {:ok, answer} -> {:ok, answer}
      {:error, _error} -> {:error, :not_json}
    end
  end

  defp answer(_body), do: {:error, :not_json}

  defp answered(content) do
    content
    |> Enum.reverse()
    |> Enum.take_while(&(not match?(%{"type" => "fallback"}, &1)))
    |> Enum.reverse()
  end

  defp report(body, milliseconds) do
    usage = if is_map(body["usage"]), do: body["usage"], else: %{}

    %{
      model: if(is_binary(body["model"]), do: body["model"]),
      milliseconds: milliseconds,
      usage: %{
        input: tokens(usage["input_tokens"]),
        cache_read: tokens(usage["cache_read_input_tokens"]),
        cache_write: tokens(usage["cache_creation_input_tokens"]),
        output: tokens(usage["output_tokens"])
      },
      body: body
    }
  end

  defp tokens(count) when is_integer(count) and count >= 0, do: count
  defp tokens(_count), do: 0

  defp read_by(%{usage: usage} = report) do
    "Inquiry read by #{report.model} in #{report.milliseconds} ms: #{usage.input} input tokens, " <>
      "#{usage.cache_read} read from the cache and #{usage.cache_write} written to it, " <>
      "#{usage.output} output tokens"
  end

  # A request Anthropic refuses for what it is, a key it does not take among them, stays refused
  # until someone changes it; anything else may pass by itself.
  defp level({:status, status, _error}) when status in 400..499 and status not in [408, 429],
    do: :error

  # Something in the request itself, such as an egress proxy that is not host:port.
  defp level({:raised, _what}), do: :error
  defp level(_failure), do: :warning

  # Anthropic's error types are words ("invalid_request_error"): anything else, which another
  # system on the way could have written, stays out of the log.
  defp kind({:status, status, %{"type" => type}}) when byte_size(type) <= 64 do
    if type =~ ~r/\A[a-z_]+\z/,
      do: "Anthropic answered #{status}, #{type}",
      else: "Anthropic answered #{status}"
  end

  defp kind({:status, status, _error}), do: "Anthropic answered #{status}"
  defp kind(:timeout), do: "no answer within the deadline"
  defp kind(:unreachable), do: "Anthropic could not be reached"
  defp kind({:raised, what}), do: "the call raised #{inspect(what)}"
  defp kind(:refusal), do: "Claude declined to read it"
  defp kind(:max_tokens), do: "Claude ran out of tokens"
  defp kind(:not_json), do: "the answer was not JSON"
  defp kind(:no_line), do: "the answer held no line of the catalogue"
end
