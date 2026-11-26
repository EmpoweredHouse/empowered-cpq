defmodule KestrowSales.Quoting do
  @moduledoc """
  Quoting for the pages: the door onto `KestrowSales.Contracts.Quoting` for a person signed in,
  and the steps that also reach field service as that person.

  Every command goes through `EhOsContract.call/3` with the person's actor, so the engine asks
  whether they may before anything else. A page hands over the params as its form sent them.
  Field service is reached with the person's session (`KestrowSales.FieldService`), and an
  answer of `{:error, :unavailable}` is recorded as an outage of `field_service`
  (`EhOsContract.Dependency.observe/3`).

  - **The installation estimate** is asked for a priced quote whose site is confirmed, from what
    its lines need, and recorded on the quote as estimated, unconfirmed.
  - **An acceptance hands the quote over**: the acceptance is recorded first, with the order id
    the order will have for good; then field service is asked to accept the order; only then is
    the handover recorded, with the number field service gave the order (`KO-NNNN`), read back
    from its `order_status`, when it answers one. When field service does not take the order,
    the quote stays accepted with its handover pending, and `hand_over/3` tries again with the
    same order id.
  """

  alias EhOsContract.{Actor, Dependency, Form, Receipt}
  alias KestrowSales.Catalog
  alias KestrowSales.Catalog.Rules
  alias KestrowSales.Clock
  alias KestrowSales.Contracts.Quoting
  alias KestrowSales.Domain.Values.Evaluation
  alias KestrowSales.FieldService
  alias KestrowSales.Quoting.{EstimateRequest, Quote, Weeks}

  # Two years of Monday weeks, the most the dashboard builds.
  @most_weeks 104

  @typedoc "A quote, as the read model `quotes` holds it."
  @type quote_row :: struct()

  @doc """
  Receives an inquiry under `quote_id`, the id the page gave it, a UUID, which is also the
  command's idempotency key: sending the same form twice receives it once. `params` hold the
  channel, who sent it, and the text.
  """
  @spec receive_inquiry(Actor.t(), String.t(), map()) :: {:ok, String.t()} | {:error, term()}
  def receive_inquiry(%Actor{} = actor, quote_id, params) do
    with {:ok, _receipt} <-
           stamped({:command, "kestrow-sales.receive_inquiry"}, params,
             actor: actor,
             form: true,
             data: %{quote_id: quote_id},
             idempotency_key: "inquiry:#{quote_id}"
           ),
         do: {:ok, quote_id}
  end

  @doc """
  Records the reading of quote `quote_id`'s inquiry by hand, as the estimator `actor`, for an
  inquiry the reader did not read: `params` are the form's, its `lines`, each with its `line_id`,
  `family` and `fields` rows (`attribute`, `value`, `confidence`, `given_by`), read as
  `EhOsContract.Form` reads them. The quote checks the lines as it checks a reading. A form sent
  twice records once; `{:error, :already_read}` for an inquiry read already, whose reading the
  quote would not take.
  """
  @spec record_reading(Actor.t(), String.t(), map()) :: {:ok, Receipt.t()} | {:error, term()}
  def record_reading(%Actor{} = actor, quote_id, params) do
    with {:ok, quote} <- quote_detail(actor, quote_id),
         :ok <- unread(quote) do
      stamped({:record, "kestrow-sales.inquiry_read"}, params,
        actor: actor,
        form: true,
        data: %{quote_id: quote_id},
        idempotency_key: "reading:#{quote_id}"
      )
    end
  end

  @doc """
  The quotes of `status`, or all of them, the newest first, a page at a time: `page` takes
  `limit:` (200 unless given, 500 at most) and `before:`, the time the last quote shown was
  received, for the page after it.
  """
  @spec pipeline(Actor.t(), atom() | nil, keyword()) :: {:ok, [quote_row()]} | {:error, term()}
  def pipeline(%Actor{} = actor, status \\ nil, page \\ []) do
    params =
      %{
        "status" => status && Atom.to_string(status),
        "limit" => page[:limit],
        "before" => page[:before] && DateTime.to_iso8601(page[:before])
      }
      |> Map.reject(fn {_name, value} -> is_nil(value) end)

    EhOsContract.call({:query, "kestrow-sales.pipeline"}, params, actor: actor)
  end

  @doc "The quote `quote_id`, or `{:error, :not_found}`."
  @spec quote_detail(Actor.t(), String.t()) :: {:ok, quote_row()} | {:error, term()}
  def quote_detail(%Actor{} = actor, quote_id) do
    case EhOsContract.call({:query, "kestrow-sales.quote_detail"}, %{"quote_id" => quote_id},
           actor: actor
         ) do
      {:ok, nil} -> {:error, :not_found}
      answer -> answer
    end
  end

  @doc "How many weeks before this one `weeks/2` reaches back."
  @spec most_weeks() :: pos_integer()
  def most_weeks, do: @most_weeks

  @doc """
  The weeks of the dashboard, from the week of `from` to this one, each Monday's week counted from
  the quotes: `KestrowSales.Quoting.Weeks` says what each figure counts. Only what the log holds:
  a week before the application ran is all zeros. At most
  #{@most_weeks} weeks back: `{:error, :too_far_back}` for a `from` before them, since every week
  asked for is built.
  """
  @spec weeks(Actor.t(), Date.t()) :: {:ok, [Weeks.week()]} | {:error, term()}
  def weeks(%Actor{} = actor, from) do
    now = Clock.current().now()

    with :ok <- within_reach(from, now),
         {:ok, quotes} <- touched_since(actor, from),
         do: {:ok, Weeks.weeks(quotes, from, now)}
  end

  @doc """
  What the catalogue's rules would make of the line `line_id` of `quote` once the corrections of
  `params` replace what was read, as `correct_line` would record it, without recording anything:
  for a page that re-checks a line as an estimator types. `params` are the correction form's,
  read as `correct_line` reads them (`EhOsContract.Form`), so a blank value clears its field.

  `{:error, changeset}` for a form `correct_line` would not take, `{:error, :not_found}` for a
  line the quote does not have, `{:error, :open_until_sent}` for a quote no longer corrected, and
  `{:error, :corrects_known_fields}` for corrections `correct_line` refuses.
  """
  @spec preview_line(quote_row(), String.t(), map()) ::
          {:ok, Evaluation.t()}
          | {:error, Ecto.Changeset.t() | :not_found | :open_until_sent | :corrects_known_fields}
  def preview_line(quote, line_id, params) do
    changeset =
      Form.changeset({:command, "kestrow-sales.correct_line"}, params,
        data: %{quote_id: quote.quote_id, line_id: line_id}
      )

    with {:ok, command} <- Form.to_struct(changeset),
         :ok <- open_until_sent(quote),
         {:ok, line} <- line_of(quote, line_id),
         :ok <- correctable(line.evaluation.family, command.corrections) do
      fields = Quote.corrected_fields(line.fields, command.corrections)
      {:ok, Rules.evaluate(line.evaluation.family, fields)}
    end
  end

  @doc """
  Asks field service when the quote could be installed, and records its estimate on the quote.
  Refused, before field service is asked, `{:error, :missing_capability}` to a person who may not
  record the estimate, `{:error, :not_priced}` for a quote that is not priced, and
  `{:error, :site_not_confirmed}` before its site is; with field service's reason when it does
  not answer.
  """
  @spec estimate_installation(Actor.t(), FieldService.session(), String.t()) ::
          {:ok, FieldService.estimate()} | {:error, term()}
  def estimate_installation(%Actor{} = actor, session, quote_id) do
    with :ok <- may(actor, "record_installation_estimate"),
         {:ok, quote} <- quote_detail(actor, quote_id),
         :ok <- priced(quote),
         {:ok, request} <- estimate_request(quote),
         {:ok, estimate} <-
           observed(fn ->
             FieldService.current().estimate_installation_window(session, request)
           end),
         {:ok, _receipt} <-
           command(
             actor,
             "record_installation_estimate",
             estimate_fields(quote_id, request, estimate)
           ),
         do: {:ok, estimate}
  end

  @doc """
  Records the customer's acceptance, with a new order id, and hands the quote over. Answers the
  order id once field service took the order, `{:error, {:handover_pending, reason}}` when it
  did not, the acceptance recorded all the same. Refused `{:error, :missing_capability}`,
  before anything is recorded, to a person who may not record the handover too.
  """
  @spec record_acceptance(Actor.t(), FieldService.session(), String.t()) ::
          {:ok, String.t()} | {:error, term()}
  def record_acceptance(%Actor{} = actor, session, quote_id) do
    fields = %{"quote_id" => quote_id, "order_id" => Ecto.UUID.generate()}

    with :ok <- may(actor, "record_handover"),
         {:ok, _receipt} <-
           command(actor, "record_customer_acceptance", fields, "accepted:#{quote_id}"),
         do: hand_over(actor, session, quote_id)
  end

  @doc """
  Hands an accepted quote to field service as its order, under the order id its acceptance
  named, and records the handover, with field service's number of the order when it gives one.
  Safe to repeat: field service takes the same order once.
  Refused `{:error, :missing_capability}`, before field service is asked, to a person who may
  not record the handover.
  """
  @spec hand_over(Actor.t(), FieldService.session(), String.t()) ::
          {:ok, String.t()} | {:error, term()}
  def hand_over(%Actor{} = actor, session, quote_id) do
    with :ok <- may(actor, "record_handover"),
         {:ok, quote} <- pending_handover(actor, quote_id),
         :ok <- accepted_by_field_service(session, quote),
         {:ok, _receipt} <-
           command(actor, "record_handover", handover_fields(session, quote)),
         do: {:ok, quote.order_id}
  end

  @doc "The progress of a handed-over quote's order, as field service reports it now."
  @spec order_status(Actor.t(), FieldService.session(), String.t()) ::
          {:ok, FieldService.order_status()} | {:error, term()}
  def order_status(%Actor{} = actor, session, quote_id) do
    with {:ok, quote} <- quote_detail(actor, quote_id),
         {:ok, order_id} <- handed_over(quote),
         do: observed(fn -> FieldService.current().order_status(session, order_id) end)
  end

  @doc """
  Confirms the quote's site and the dates the installation is requested between. `params` are
  the form's: `site_address`, `postcode`, `requested_from` and `requested_to` (ISO 8601).
  """
  @spec confirm_site(Actor.t(), String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def confirm_site(%Actor{} = actor, quote_id, params),
    do: form_command(actor, "confirm_site_details", quote_id, params)

  @doc """
  Corrects a line with an estimator's values. `params` are the correction form's, as
  `preview_line/3` reads them, with the `line_id`.
  """
  @spec correct_line(Actor.t(), String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def correct_line(%Actor{} = actor, quote_id, params),
    do: form_command(actor, "correct_line", quote_id, params)

  @doc "Records the questions the customer was asked, `params[\"questions\"]`."
  @spec request_information(Actor.t(), String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def request_information(%Actor{} = actor, quote_id, params),
    do: form_command(actor, "request_information", quote_id, params)

  @doc "An engineer approves a non-standard line: `line_id`, and a `note` if any."
  @spec approve_line(Actor.t(), String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def approve_line(%Actor{} = actor, quote_id, params),
    do: form_command(actor, "approve_line", quote_id, params)

  @doc "An engineer rejects a non-standard line, back to an estimator: `line_id`, `note`."
  @spec reject_line(Actor.t(), String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def reject_line(%Actor{} = actor, quote_id, params),
    do: form_command(actor, "reject_line", quote_id, params)

  @doc "Sends the quote: records it sent, valid for 14 days. Nothing is emailed."
  @spec send_quote(Actor.t(), String.t()) :: {:ok, struct()} | {:error, term()}
  def send_quote(%Actor{} = actor, quote_id),
    do: form_command(actor, "send_quote", quote_id, %{})

  @doc "Records the customer's decline, with their reason in `note` if they gave one."
  @spec record_decline(Actor.t(), String.t(), map()) :: {:ok, struct()} | {:error, term()}
  def record_decline(%Actor{} = actor, quote_id, params),
    do: form_command(actor, "record_customer_decline", quote_id, params)

  @doc "What field service is asked to estimate for `quote`: what all its lines need together."
  @spec estimate_request(quote_row()) ::
          {:ok, FieldService.estimate_request()} | {:error, :site_not_confirmed}
  def estimate_request(%{postcode: nil}), do: {:error, :site_not_confirmed}

  def estimate_request(quote) do
    evaluations = Enum.map(quote.lines, & &1.evaluation)
    {:ok, EstimateRequest.of(evaluations, quote.postcode, quote.requested_from)}
  end

  @doc """
  The order an accepted quote becomes in field service, with the catalogue's labels, or the ids
  of what the catalogue no longer has.
  """
  @spec order(quote_row()) :: FieldService.order()
  def order(quote) do
    %{
      order_id: quote.order_id,
      quote_reference: quote.reference,
      customer_name: quote.customer_name,
      site_address: quote.site_address,
      postcode: quote.postcode,
      requested_from: quote.requested_from,
      requested_to: quote.requested_to,
      lines: Enum.map(quote.lines, &order_line/1)
    }
  end

  defp order_line(line) do
    evaluation = line.evaluation

    %{
      line_id: line.line_id,
      product_label:
        evaluation.product_label || label(Catalog.family(evaluation.family), evaluation.family),
      configuration:
        Enum.map(evaluation.configuration, &%{attribute: &1.attribute, value: &1.value}),
      quantity: evaluation.quantity,
      components: Enum.map(evaluation.components, &component/1),
      required_qualifications: evaluation.required_qualifications,
      install_minutes_per_unit: evaluation.install_minutes_per_unit
    }
  end

  defp component(need) do
    %{
      sku: need.sku,
      label: need.label || label(Catalog.component(need.sku), need.sku),
      quantity: need.quantity,
      lead_days: need.lead_days
    }
  end

  # A quote priced under an older catalogue may name what this one no longer has: its id stands in.
  defp label(nil, id), do: id
  defp label(%{label: label}, _id), do: label

  defp line_of(quote, line_id) do
    case Enum.find(quote.lines, &(&1.line_id == line_id)) do
      nil -> {:error, :not_found}
      line -> {:ok, line}
    end
  end

  # The quotes the weeks from `from` count: received, sent or answered since, or lapsed since,
  # which a quote sent 14 days before does; a day more for London's summer hour.
  defp touched_since(actor, from) do
    since = DateTime.new!(Date.add(from, -15), ~T[00:00:00])

    EhOsContract.call(
      {:query, "kestrow-sales.pipeline"},
      %{"since" => DateTime.to_iso8601(since)},
      actor: actor
    )
  end

  # By the Monday of each week, since every week from the week of `from` is built.
  defp within_reach(from, now) do
    this_week = now |> Clock.date() |> Date.beginning_of_week(:monday)
    earliest = Date.add(this_week, -7 * @most_weeks)

    if Date.compare(Date.beginning_of_week(from, :monday), earliest) == :lt,
      do: {:error, :too_far_back},
      else: :ok
  end

  # The lifecycle `correct_line` runs in: a quote is corrected while in review or priced.
  defp open_until_sent(%{status: status}) when status in [:in_review, :priced], do: :ok
  defp open_until_sent(_sent), do: {:error, :open_until_sent}

  defp correctable(family, corrections) do
    if Quote.corrects_known_fields?(family, corrections),
      do: :ok,
      else: {:error, :corrects_known_fields}
  end

  # The estimate, with what field service was asked for it: the quote refuses it if its lines or
  # site changed while field service answered.
  defp estimate_fields(quote_id, request, estimate) do
    %{
      "quote_id" => quote_id,
      "earliest_start" => Date.to_iso8601(estimate.earliest_start),
      "estimated_end" => Date.to_iso8601(estimate.estimated_end),
      "limited_by" => Atom.to_string(estimate.limited_by),
      "qualified_installers" => estimate.qualified_installers,
      "asked" => %{request | requested_from: Date.to_iso8601(request.requested_from)}
    }
  end

  defp pending_handover(actor, quote_id) do
    case quote_detail(actor, quote_id) do
      {:ok, %{status: :accepted} = quote} -> {:ok, quote}
      {:ok, _not_accepted} -> {:error, :not_accepted}
      refused -> refused
    end
  end

  # The order's number is field service's; a handover is recorded without it when field service
  # does not say it now, since the order is taken all the same.
  defp handover_fields(session, quote) do
    fields = %{"quote_id" => quote.quote_id, "order_id" => quote.order_id}

    case observed(fn -> FieldService.current().order_status(session, quote.order_id) end) do
      {:ok, %{order_reference: reference}} when is_binary(reference) ->
        Map.put(fields, "order_reference", reference)

      _no_number ->
        fields
    end
  end

  defp accepted_by_field_service(session, quote) do
    case observed(fn -> FieldService.current().accept_order(session, order(quote)) end) do
      :ok -> :ok
      {:error, reason} -> {:error, {:handover_pending, reason}}
    end
  end

  # Field service is reached only by someone who may record what it answers, so a person who
  # could not use the answer never makes the call. The engine still decides the command itself.
  # The credential's capabilities are read here, not asked of the Authorizer, which has no public
  # call for it: docs/platform-issues.md.
  defp may(actor, command) do
    if MapSet.member?(actor.capabilities, "kestrow-sales.#{command}"),
      do: :ok,
      else: {:error, :missing_capability}
  end

  defp unread(%{status: :received}), do: :ok
  defp unread(_read), do: {:error, :already_read}

  defp priced(%{status: :priced}), do: :ok
  defp priced(_quote), do: {:error, :not_priced}

  defp handed_over(%{status: :handed_over, order_id: order_id}), do: {:ok, order_id}
  defp handed_over(_quote), do: {:error, :not_handed_over}

  defp observed(call), do: Dependency.observe(Quoting, :field_service, call)

  # A page's form, sent as the form sent it, for the quote the page is about.
  defp form_command(actor, name, quote_id, params) do
    stamped({:command, "kestrow-sales.#{name}"}, params,
      actor: actor,
      form: true,
      data: %{quote_id: quote_id}
    )
  end

  # A command or a record, its events stamped with KestrowSales.Clock's now: the time the
  # application runs on, which a test fixes, and in production the same as the log's own.
  defp stamped(name, params, opts) do
    EhOsContract.Clock.at(Clock.current().now(), fn -> EhOsContract.call(name, params, opts) end)
  end

  defp command(actor, name, fields, idempotency_key \\ nil) do
    stamped({:command, "kestrow-sales.#{name}"}, fields,
      actor: actor,
      idempotency_key: idempotency_key
    )
  end
end
