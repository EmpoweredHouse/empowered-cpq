defmodule KestrowSales.Quoting.Quotes do
  @moduledoc """
  The quotes as estimators and engineers see them: one row a quote, its lines with their
  evaluations and progress, its price, its site, field service's estimate and the handover. In
  the transaction of each event, so a page reads what a command decided as soon as it returns.

  It also keeps what the pipeline and the dashboard ask of a quote without reading its events:
  its `route`, the most senior person any line needed (an engineer, else an estimator, else
  nobody: `auto`); when it was first priced, first asked about and answered, which the promise
  to price or ask within four hours is measured by; and, on each line, every reason it was
  referred to a person with, which a correction does not erase.

  A second reading of an inquiry, which the quote does not check, changes nothing here either.
  """

  use KestrowSales.Contracts.Quoting, read_model: :quotes

  import Ecto.Query, only: [from: 2]

  alias KestrowSales.Domain.Values.QuoteLine

  @no_estimate [
    earliest_start: nil,
    estimated_end: nil,
    limited_by: nil,
    qualified_installers: nil
  ]

  @impl true
  def inquiry_received(%InquiryReceived{} = event) do
    row = %{
      quote_id: event.quote_id,
      reference: event.reference,
      status: :received,
      channel: event.channel,
      customer_name: event.customer_name,
      raw_text: event.raw_text,
      received_at: event.__meta__.occurred_at,
      lines: [],
      questions_asked: [],
      handover: :not_due
    }

    repo().insert_all(Row, [row], on_conflict: :nothing, conflict_target: [:quote_id])
    :ok
  end

  @impl true
  def inquiry_read(%InquiryRead{} = event) do
    change(event.quote_id, fn
      %Row{status: :received} ->
        [
          status: :read,
          site_hint: event.site_hint,
          needed_by: event.needed_by,
          requested_from_hint: event.requested_from_hint,
          requested_to_hint: event.requested_to_hint,
          contact_name: event.contact_name
        ]

      _read_before ->
        []
    end)
  end

  @impl true
  def line_evaluated(%LineEvaluated{} = event),
    do: change(event.quote_id, &[lines: put_line(&1.lines, line(event))])

  @impl true
  def line_corrected(%LineCorrected{} = event) do
    change(event.quote_id, fn row ->
      [lines: put_line(row.lines, line(event)), status: :in_review, total: nil] ++ @no_estimate
    end)
  end

  @impl true
  def line_referred_to_estimator(%LineReferredToEstimator{} = event),
    do: referred(event, :with_estimator, :estimator)

  @impl true
  def line_referred_to_engineer(%LineReferredToEngineer{} = event),
    do: referred(event, :with_engineer, :engineer)

  @impl true
  def information_requested(%InformationRequested{} = event) do
    change(event.quote_id, fn row ->
      [
        questions_asked: row.questions_asked ++ event.questions,
        information_requested_at: row.information_requested_at || event.__meta__.occurred_at
      ]
    end)
  end

  @impl true
  def line_approved_by_engineer(%LineApprovedByEngineer{} = event),
    do: progressed(event, :approved, [])

  @impl true
  def line_rejected_by_engineer(%LineRejectedByEngineer{} = event),
    do: progressed(event, :checked, [])

  @impl true
  def line_priced(%LinePriced{} = event), do: progressed(event, :priced, [])

  @impl true
  def all_lines_priced(%AllLinesPriced{} = event) do
    change(event.quote_id, fn row ->
      [
        status: :priced,
        total: event.total,
        route: row.route || :auto,
        priced_at: row.priced_at || event.__meta__.occurred_at
      ]
    end)
  end

  @impl true
  def site_details_confirmed(%SiteDetailsConfirmed{} = event) do
    set(
      event.quote_id,
      [
        site_address: event.site_address,
        postcode: event.postcode,
        requested_from: event.requested_from,
        requested_to: event.requested_to
      ] ++ @no_estimate
    )
  end

  @impl true
  def installation_estimated(%InstallationEstimated{} = event) do
    set(event.quote_id,
      earliest_start: event.earliest_start,
      estimated_end: event.estimated_end,
      limited_by: event.limited_by,
      qualified_installers: event.qualified_installers
    )
  end

  @impl true
  def sent_to_customer(%SentToCustomer{} = event) do
    set(event.quote_id,
      status: :sent,
      sent_at: event.__meta__.occurred_at,
      valid_until: event.valid_until
    )
  end

  @impl true
  def customer_accepted(%CustomerAccepted{} = event) do
    set(event.quote_id,
      status: :accepted,
      order_id: event.order_id,
      handover: :pending,
      answered_at: event.__meta__.occurred_at
    )
  end

  @impl true
  def customer_declined(%CustomerDeclined{} = event),
    do: set(event.quote_id, status: :declined, answered_at: event.__meta__.occurred_at)

  @impl true
  def lapsed(%Lapsed{} = event), do: set(event.quote_id, status: :expired)

  @impl true
  def order_handed_over(%OrderHandedOver{} = event) do
    set(event.quote_id,
      status: :handed_over,
      handover: :handed_over,
      order_reference: event.order_reference
    )
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp line(event) do
    %QuoteLine{
      line_id: event.line_id,
      fields: event.fields,
      evaluation: event.evaluation,
      progress: :checked
    }
  end

  defp referred(event, progress, route) do
    change(event.quote_id, fn row ->
      lines =
        Enum.map(row.lines, fn
          %QuoteLine{line_id: id} = line when id == event.line_id ->
            %{line | progress: progress, referred_with: with_reasons(line, event.reasons)}

          line ->
            line
        end)

      [lines: lines, status: :in_review, route: senior(row.route, route)]
    end)
  end

  defp with_reasons(line, reasons), do: Enum.uniq((line.referred_with || []) ++ reasons)

  defp senior(:engineer, _route), do: :engineer
  defp senior(_route, route), do: route

  defp progressed(event, progress, changes) do
    change(event.quote_id, fn row ->
      lines =
        Enum.map(row.lines, fn
          %QuoteLine{line_id: id} = line when id == event.line_id -> %{line | progress: progress}
          line -> line
        end)

      [{:lines, lines} | changes]
    end)
  end

  # A line checked again keeps the reasons it was referred with before.
  defp put_line(lines, line) do
    case Enum.find_index(lines, &(&1.line_id == line.line_id)) do
      nil ->
        List.insert_at(lines, -1, line)

      index ->
        List.update_at(lines, index, &%{line | referred_with: &1.referred_with})
    end
  end

  defp set(quote_id, changes), do: change(quote_id, fn _row -> changes end)

  # A quote this read model has no row of has nothing to change.
  defp change(quote_id, changes) do
    with %Row{} = row <- repo().get(Row, quote_id),
         [_ | _] = set <- changes.(row) do
      repo().update_all(from(r in Row, where: r.quote_id == ^quote_id), set: set)
    end

    :ok
  end

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end

defmodule KestrowSales.Quoting.Pipeline do
  @moduledoc "The pipeline: every quote, or those of one status, the newest first."

  use KestrowSales.Contracts.Quoting, query: :pipeline

  import Ecto.Query

  @impl true
  def pipeline(%Pipeline{status: nil}, _ctx),
    do: from(r in Row, order_by: [desc: r.received_at]) |> repo().all()

  def pipeline(%Pipeline{status: status}, _ctx),
    do:
      from(r in Row, where: r.status == ^status, order_by: [desc: r.received_at]) |> repo().all()

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end

defmodule KestrowSales.Quoting.QuoteDetail do
  @moduledoc "One quote, as the pipeline holds it."

  use KestrowSales.Contracts.Quoting, query: :quote_detail

  @impl true
  def quote_detail(%QuoteDetail{quote_id: id}, _ctx),
    do: EhOsContract.Config.fetch!(:repo).get(Row, id)
end
