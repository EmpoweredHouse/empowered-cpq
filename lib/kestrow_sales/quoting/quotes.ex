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

  alias KestrowSales.Quoting.Lines

  @no_estimate [
    earliest_start: nil,
    estimated_end: nil,
    limited_by: nil,
    qualified_installers: nil,
    estimated_at: nil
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
    read_by = reader(event.__meta__.actor)

    change(event.quote_id, fn
      %Row{status: :received} ->
        [
          status: :read,
          route: read_route(read_by),
          site_hint: event.site_hint,
          needed_by: event.needed_by,
          requested_from_hint: event.requested_from_hint,
          requested_to_hint: event.requested_to_hint,
          contact_name: event.contact_name,
          contact_role: event.contact_role,
          read_at: event.__meta__.occurred_at,
          read_by: read_by
        ]

      _read_before ->
        []
    end)
  end

  @impl true
  def line_evaluated(%LineEvaluated{} = event),
    do: change(event.quote_id, &[lines: put_line(&1.lines, Lines.checked(event))])

  @impl true
  def line_corrected(%LineCorrected{} = event) do
    change(event.quote_id, fn row ->
      [lines: put_line(row.lines, Lines.checked(event)), status: :in_review, total: nil] ++
        @no_estimate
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
    do: decided(event, :approved, :approved)

  @impl true
  def line_rejected_by_engineer(%LineRejectedByEngineer{} = event),
    do: decided(event, :rejected, :checked)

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
        site_confirmed_at: event.__meta__.occurred_at,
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
      qualified_installers: event.qualified_installers,
      estimated_at: event.__meta__.occurred_at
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
  def customer_declined(%CustomerDeclined{} = event) do
    set(event.quote_id,
      status: :declined,
      answered_at: event.__meta__.occurred_at,
      decline_note: event.note
    )
  end

  @impl true
  def lapsed(%Lapsed{} = event), do: set(event.quote_id, status: :expired)

  @impl true
  def order_handed_over(%OrderHandedOver{} = event) do
    set(event.quote_id,
      status: :handed_over,
      handover: :handed_over,
      order_reference: event.order_reference,
      handed_over_at: event.__meta__.occurred_at
    )
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp referred(event, progress, route) do
    change(event.quote_id, fn row ->
      lines =
        Lines.change(row.lines, event.line_id, fn line ->
          %{line | progress: progress, referred_with: with_reasons(line, event.reasons)}
        end)

      [lines: lines, status: :in_review, route: senior(row.route, route)]
    end)
  end

  defp with_reasons(line, reasons), do: Enum.uniq((line.referred_with || []) ++ reasons)

  defp senior(:engineer, _route), do: :engineer
  defp senior(_route, route), do: route

  defp progressed(event, progress, changes),
    do: changed_line(event, changes, &%{&1 | progress: progress})

  # An engineer's decision, kept on the line with who made it and when, for a page to show again.
  defp decided(event, decision, progress) do
    changed_line(event, [], fn line ->
      %{
        line
        | progress: progress,
          decision: decision,
          decision_note: event.note,
          decided_by: person(event.__meta__.actor),
          decided_at: event.__meta__.occurred_at
      }
    end)
  end

  defp changed_line(event, changes, change),
    do:
      change(event.quote_id, &[{:lines, Lines.change(&1.lines, event.line_id, change)} | changes])

  # A quote an estimator read by hand needed a person, whatever its lines need after.
  defp read_route(:estimator), do: :estimator
  defp read_route(:reading_assistant), do: nil

  # Who recorded a reading, by the actor the log names: the reading assistant (an atom in a
  # contract's scenarios), or else a person, an estimator, by hand.
  defp reader(actor) when actor in ["system:reading_assistant", :reading_assistant],
    do: :reading_assistant

  defp reader(_person), do: :estimator

  # A person's id, as the log names a credential's subject; nobody for the application's own.
  defp person("actor:" <> subject), do: subject
  defp person(_not_a_person), do: nil

  # A line checked again keeps the reasons it was referred with before, and loses an engineer's
  # decision, which was on the line as it stood: a line referred again waits for a new one.
  defp put_line(lines, line),
    do: Lines.put(lines, line, &%{&2 | referred_with: &1.referred_with})

  # A change that needs nothing of the row: a quote this read model has no row of changes nothing.
  defp set(quote_id, changes) do
    repo().update_all(from(r in Row, where: r.quote_id == ^quote_id), set: changes)
    :ok
  end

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
  @moduledoc """
  The pipeline: the quotes of one status, or all, the newest first, a page at a time: 200 unless
  the query says, 500 at most, the next page those received before the last one shown. Or, for
  the dashboard, every quote received, sent or answered since a time, which the weeks asked for
  bound.
  """

  use KestrowSales.Contracts.Quoting, query: :pipeline

  import Ecto.Query

  @page 200
  @most 500

  @impl true
  def pipeline(%Pipeline{} = query, _ctx) do
    from(r in Row, order_by: [desc: r.received_at])
    |> of_status(query.status)
    |> received_before(query.before)
    |> touched_since(query.since)
    |> page(query)
    |> repo().all()
  end

  defp of_status(rows, nil), do: rows
  defp of_status(rows, status), do: where(rows, [r], r.status == ^status)

  defp received_before(rows, nil), do: rows
  defp received_before(rows, before), do: where(rows, [r], r.received_at < ^before)

  defp touched_since(rows, nil), do: rows

  defp touched_since(rows, since),
    do:
      where(
        rows,
        [r],
        r.received_at >= ^since or r.sent_at >= ^since or r.answered_at >= ^since
      )

  defp page(rows, %Pipeline{since: since, limit: nil}) when since != nil, do: rows
  defp page(rows, %Pipeline{limit: nil}), do: limit(rows, ^@page)
  defp page(rows, %Pipeline{limit: wanted}), do: limit(rows, ^min(wanted, @most))

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end

defmodule KestrowSales.Quoting.QuoteDetail do
  @moduledoc "One quote, as the pipeline holds it."

  use KestrowSales.Contracts.Quoting, query: :quote_detail

  @impl true
  def quote_detail(%QuoteDetail{quote_id: id}, _ctx),
    do: EhOsContract.Config.fetch!(:repo).get(Row, id)
end
