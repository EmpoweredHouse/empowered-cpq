defmodule KestrowSales.Quoting.CheckWhatWasRead do
  @moduledoc """
  Checks the lines of an inquiry once it is read. In the transaction that records the reading: a
  reading whose lines were not checked would leave the quote standing still with nothing to show.
  """

  use KestrowSales.Contracts.Quoting, policy: :check_what_was_read

  @impl true
  def inquiry_read(%InquiryRead{quote_id: id}), do: issue(%EvaluateLines{quote_id: id})
end

defmodule KestrowSales.Quoting.RouteLine do
  @moduledoc """
  Sends each line where its reasons send it. In the transaction that checked the line, so a
  person who corrects one sees at once where it went.
  """

  use KestrowSales.Contracts.Quoting, policy: :route_line

  @impl true
  def line_evaluated(%LineEvaluated{} = event),
    do: route(event.quote_id, event.line_id, event.evaluation.reasons)

  @impl true
  def line_corrected(%LineCorrected{} = event),
    do: route(event.quote_id, event.line_id, event.evaluation.reasons)

  @impl true
  def line_approved_by_engineer(%LineApprovedByEngineer{quote_id: id, line_id: line}),
    do: issue(%PriceLine{quote_id: id, line_id: line})

  @impl true
  def line_rejected_by_engineer(%LineRejectedByEngineer{quote_id: id, line_id: line}),
    do: issue(%ReferToEstimator{quote_id: id, line_id: line})

  defp route(id, line, []), do: issue(%PriceLine{quote_id: id, line_id: line})

  defp route(id, line, reasons) do
    if Enum.all?(reasons, &(&1.kind == :non_standard)),
      do: issue(%ReferToEngineer{quote_id: id, line_id: line}),
      else: issue(%ReferToEstimator{quote_id: id, line_id: line})
  end
end

defmodule KestrowSales.Quoting.QuoteValidity do
  @moduledoc "Lets a sent quote lapse at the end of its validity, unless the customer answered."

  use KestrowSales.Contracts.Quoting, process_manager: :quote_validity

  @impl true
  def validity_ends(state), do: issue(%ExpireQuote{quote_id: state.quote_id})
end

defmodule KestrowSales.Quoting.ReadInquiry do
  @moduledoc """
  Has the inquiry reader read a received inquiry, and records what it read as the reading
  assistant. After the commit, as an Oban job: the reader is outside the application, and an
  inquiry it could not read waits, as the domain says, for an estimator to fill it by hand.

  The recording is keyed by the received event's id, so a second delivery records nothing more,
  and an inquiry read already, as the seed reads its own, is not read again.
  The reader answering `{:error, :unavailable}` is recorded as an outage of `inquiry_reader`
  (`EhOsContract.Dependency.observe/3`), which the promise to price or ask within four hours
  waits on. Lines are numbered in the order the reader gives them: `line-1`, `line-2`, …
  """

  use KestrowSales.Contracts.Quoting, effect: :read_inquiry

  alias EhOsContract.{Actor, Dependency}
  alias KestrowSales.Contracts.Quoting
  alias KestrowSales.Domain.Values.{LineField, LineRead}
  alias KestrowSales.InquiryReader
  alias KestrowSales.Quoting.QuoteDetail

  @impl true
  def inquiry_received(%InquiryReceived{} = event) do
    if read?(event.quote_id), do: :ok, else: recorded(read(event))
  end

  @doc """
  Reads the inquiry `event` received with `reader`, the configured one unless given, and records
  the reading, as the effect does: the seed reads its sample inquiries with it, under the same
  key, so the effect's later run records nothing.
  """
  @spec read(InquiryReceived.t(), module()) :: {:ok, EhOsContract.Receipt.t()} | {:error, term()}
  def read(%InquiryReceived{} = event, reader \\ InquiryReader.current()) do
    received_on = KestrowSales.Clock.date(event.__meta__.occurred_at)

    with {:ok, reading} <-
           Dependency.observe(Quoting, :inquiry_reader, fn ->
             reader.read(event.raw_text, received_on)
           end) do
      EhOsContract.record(Quoting, reading(event, reading),
        actor: Actor.system(:reading_assistant),
        idempotency_key: "inquiry-read:#{event.__meta__.id}"
      )
    end
  end

  defp recorded({:ok, _receipt}), do: :ok
  defp recorded(error), do: error

  # A quote read already, by the seed under this effect's key or by an estimator by hand: its
  # recording would add nothing, so the reader, which may be Claude, is not asked. The quote's
  # query module reads the row, given what the engine gives a query: the engine has no way for
  # an effect to ask whether its fact is recorded, and refuses the query itself to an actor its
  # `by:` does not name (docs/platform-issues.md).
  defp read?(quote_id) do
    query = %Quoting.Queries.QuoteDetail{quote_id: quote_id}

    case QuoteDetail.quote_detail(query, %{actor: Actor.system(:reading_assistant)}) do
      %{status: :received} -> false
      nil -> false
      _read -> true
    end
  end

  defp reading(event, reading) do
    lines =
      reading.lines
      |> Enum.with_index(1)
      |> Enum.map(fn {line, index} ->
        %LineRead{line_id: "line-#{index}", family: line.family, fields: fields(line.fields)}
      end)

    %Quoting.Events.InquiryRead{
      quote_id: event.quote_id,
      lines: lines,
      site_hint: reading.site_hint,
      needed_by: reading.needed_by,
      requested_from_hint: reading.requested_from,
      requested_to_hint: reading.requested_to,
      contact_name: reading.contact_name,
      contact_role: reading.contact_role
    }
  end

  defp fields(fields) do
    for field <- fields do
      %LineField{
        attribute: field.attribute,
        value: field.value,
        confidence: field.confidence,
        source: field.source,
        given_by: :read
      }
    end
  end
end
