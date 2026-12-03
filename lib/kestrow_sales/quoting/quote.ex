defmodule KestrowSales.Quoting.Quote do
  @moduledoc """
  What a quote decides. The catalogue's rules (`KestrowSales.Catalog.Rules`) evaluate a line
  whenever it is read or corrected, and the evaluation is recorded with the line, so a later
  decision reads what the rules said then, not what a newer catalogue would say.

  The reference, `KQ-NNNN`, comes with the command: the host gives it
  (`KestrowSales.Quoting.References`), so the decision copies it and stays the same on every
  replay.

  One thing the contract does not state, decided here:

  - A quote is valid for 14 days, the day it is sent the first of them, so it says it is valid
    until the 13th day after it. The validity watch (`quote_validity`) lets it lapse 14 days to the
    hour after it was sent, never before the day it names has ended.
  """

  use KestrowSales.Contracts.Quoting, aggregate: :quote

  alias KestrowSales.Catalog
  alias KestrowSales.Catalog.Rules
  alias KestrowSales.Domain.Values.{Correction, LineField, QuoteLine}
  alias KestrowSales.Quoting.{EstimateRequest, Lines, Order}

  # The days after the day it is sent, which is the first of its 14.
  @valid_days_after 13

  @impl true
  def receive_inquiry(_command, %State{status: status}) when status != nil,
    do: reject(:received_once)

  def receive_inquiry(%ReceiveInquiry{} = command, _state) do
    emit(%InquiryReceived{
      quote_id: command.quote_id,
      reference: command.reference,
      channel: command.channel,
      customer_name: command.customer_name,
      raw_text: command.raw_text
    })
  end

  @impl true
  def evaluate_lines(_command, %State{lines: [_checked | _]}), do: reject(:checked_once)

  def evaluate_lines(%EvaluateLines{quote_id: id}, %State{read_lines: read}) do
    emit(
      for {line, line_id} <- Enum.zip(read, line_ids(read)) do
        %LineEvaluated{
          quote_id: id,
          line_id: line_id,
          fields: line.fields,
          evaluation: Rules.evaluate(line.family, line.fields)
        }
      end
    )
  end

  # Each line read is checked under an id of its own, so none replaces another: a line whose id
  # an earlier one has, as a reading recorded by hand may give, takes the next free `line-N`.
  defp line_ids(read) do
    {ids, _taken} =
      Enum.map_reduce(read, MapSet.new(), fn line, taken ->
        id = if line.line_id in taken, do: free_id(taken, length(read)), else: line.line_id
        {id, MapSet.put(taken, id)}
      end)

    ids
  end

  defp free_id(taken, count) do
    Enum.find_value(1..(count + MapSet.size(taken)), fn n ->
      id = "line-#{n}"
      if id in taken, do: nil, else: id
    end)
  end

  @impl true
  def price_line(%PriceLine{} = command, state),
    do: price(command, line(state, command.line_id), state)

  @impl true
  def refer_to_estimator(%ReferToEstimator{} = command, state),
    do: to_estimator(command, line(state, command.line_id))

  @impl true
  def refer_to_engineer(%ReferToEngineer{} = command, state),
    do: to_engineer(command, line(state, command.line_id))

  @impl true
  def correct_line(%CorrectLine{} = command, state),
    do: correct(command, line(state, command.line_id))

  @impl true
  def request_information(%RequestInformation{} = command, state) do
    cond do
      Enum.all?(command.questions, &(String.trim(&1) == "")) ->
        reject(:asks_something)

      Enum.any?(state.lines, &(&1.progress == :with_estimator)) ->
        emit(%InformationRequested{quote_id: command.quote_id, questions: command.questions})

      true ->
        reject(:asked_while_a_line_waits)
    end
  end

  @impl true
  def approve_line(%ApproveLine{} = command, state),
    do: approve(command, line(state, command.line_id))

  @impl true
  def reject_line(%RejectLine{} = command, state),
    do: refuse(command, line(state, command.line_id))

  @impl true
  def confirm_site_details(%ConfirmSiteDetails{} = command, _state) do
    if Date.compare(command.requested_to, command.requested_from) == :lt do
      reject(:requested_in_order)
    else
      emit(%SiteDetailsConfirmed{
        quote_id: command.quote_id,
        site_address: command.site_address,
        postcode: command.postcode,
        requested_from: command.requested_from,
        requested_to: command.requested_to
      })
    end
  end

  @impl true
  def record_installation_estimate(_command, %State{site_confirmed: false}),
    do: reject(:estimated_when_priced_for_a_site)

  def record_installation_estimate(%RecordInstallationEstimate{asked: nil} = command, _state),
    do: estimated(command)

  # An estimate asked for details the quote no longer has would date an installation it does not
  # describe: another estimator corrected a line, or confirmed another site, in between.
  def record_installation_estimate(%RecordInstallationEstimate{asked: asked} = command, state) do
    if Map.from_struct(asked) == asked_now(state),
      do: estimated(command),
      else: reject(:estimated_for_the_details_asked)
  end

  @impl true
  def send_quote(%SendQuote{} = command, %State{site_confirmed: true, estimated: true}) do
    sent_on = KestrowSales.Clock.date(command.__meta__.occurred_at)

    emit(%SentToCustomer{
      quote_id: command.quote_id,
      valid_until: Date.add(sent_on, @valid_days_after)
    })
  end

  def send_quote(_command, _state), do: reject(:sent_when_ready)

  # The acceptance hands the order over at once, as the publication carries it: sales waits for
  # no answer from field service.
  @impl true
  def record_customer_acceptance(%RecordCustomerAcceptance{} = command, state) do
    emit([
      %CustomerAccepted{quote_id: command.quote_id, order_id: command.order_id},
      %OrderHandedOver{
        quote_id: command.quote_id,
        order_id: command.order_id,
        quote_reference: state.reference,
        customer_name: state.customer_name,
        site_address: state.site_address,
        postcode: state.postcode,
        requested_from: state.requested_from,
        requested_to: state.requested_to,
        lines: Order.lines(state.lines)
      }
    ])
  end

  @impl true
  def record_customer_decline(%RecordCustomerDecline{} = command, _state),
    do: emit(%CustomerDeclined{quote_id: command.quote_id, note: command.note})

  @impl true
  def expire_quote(%ExpireQuote{quote_id: id}, _state), do: emit(%Lapsed{quote_id: id})

  @impl true
  def evolve(state, %InquiryReceived{} = event),
    do: %{state | reference: event.reference, customer_name: event.customer_name}

  def evolve(%State{read_lines: []} = state, %InquiryRead{lines: lines}),
    do: %{state | read_lines: lines}

  def evolve(state, %LineEvaluated{} = event), do: checked(state, event)
  def evolve(state, %LineCorrected{} = event), do: %{checked(state, event) | estimated: false}

  def evolve(state, %LineReferredToEstimator{line_id: id}),
    do: progressed(state, id, :with_estimator)

  def evolve(state, %LineReferredToEngineer{line_id: id}),
    do: progressed(state, id, :with_engineer)

  def evolve(state, %LineApprovedByEngineer{line_id: id}), do: progressed(state, id, :approved)
  def evolve(state, %LineRejectedByEngineer{line_id: id}), do: progressed(state, id, :checked)
  def evolve(state, %LinePriced{line_id: id}), do: progressed(state, id, :priced)

  def evolve(state, %SiteDetailsConfirmed{} = event) do
    %{
      state
      | site_confirmed: true,
        estimated: false,
        site_address: event.site_address,
        postcode: event.postcode,
        requested_from: event.requested_from,
        requested_to: event.requested_to
    }
  end

  def evolve(state, %InstallationEstimated{}), do: %{state | estimated: true}
  def evolve(state, %CustomerAccepted{order_id: order}), do: %{state | order_id: order}
  def evolve(state, _), do: state

  defp price(_command, nil, _state), do: reject(:line_on_the_quote)

  defp price(command, line, state) do
    others = Enum.reject(state.lines, &(&1.line_id == line.line_id))

    # Each emit names its events as literals, which the engine checks against `emits:` when this
    # compiles: so the line's price is written once for each way it is priced.
    cond do
      not priceable?(line) ->
        reject(:priced_when_nothing_stops_it)

      Enum.all?(others, &(&1.progress == :priced)) ->
        emit([
          %LinePriced{
            quote_id: command.quote_id,
            line_id: line.line_id,
            line_price: line.evaluation.line_price
          },
          %AllLinesPriced{quote_id: command.quote_id, total: total(state.lines)}
        ])

      true ->
        emit(%LinePriced{
          quote_id: command.quote_id,
          line_id: line.line_id,
          line_price: line.evaluation.line_price
        })
    end
  end

  # Nothing stops a line that has a price, is not priced yet, and has no reason left but those
  # an engineer approved.
  defp priceable?(%QuoteLine{progress: :priced}), do: false
  defp priceable?(%QuoteLine{evaluation: %{line_price: nil}}), do: false
  defp priceable?(%QuoteLine{evaluation: %{reasons: []}}), do: true
  defp priceable?(%QuoteLine{progress: :approved}), do: true
  defp priceable?(_line), do: false

  defp total(lines), do: lines |> Enum.map(& &1.evaluation.line_price) |> Enum.sum()

  defp to_estimator(_command, nil), do: reject(:line_on_the_quote)

  defp to_estimator(command, line) do
    emit(%LineReferredToEstimator{
      quote_id: command.quote_id,
      line_id: line.line_id,
      reasons: line.evaluation.reasons
    })
  end

  defp to_engineer(_command, nil), do: reject(:line_on_the_quote)

  defp to_engineer(command, line) do
    emit(%LineReferredToEngineer{
      quote_id: command.quote_id,
      line_id: line.line_id,
      reasons: line.evaluation.reasons
    })
  end

  defp correct(_command, nil), do: reject(:line_on_the_quote)

  defp correct(command, line) do
    family = line.evaluation.family

    if corrects_known_fields?(family, command.corrections) do
      fields = corrected_fields(line.fields, command.corrections)

      emit(%LineCorrected{
        quote_id: command.quote_id,
        line_id: line.line_id,
        fields: fields,
        evaluation: Rules.evaluate(family, fields)
      })
    else
      reject(:corrects_known_fields)
    end
  end

  @doc """
  Whether `corrections` name a field or more, each the quantity or an attribute of the product
  family `family`: what `correct_line` takes, and a preview of it checks.
  """
  @spec corrects_known_fields?(String.t(), [Correction.t()]) :: boolean()
  def corrects_known_fields?(family, corrections) do
    known = Catalog.fields(family)
    corrections != [] and Enum.all?(corrections, &(&1.attribute in known))
  end

  @doc """
  A line's `fields` once an estimator's `corrections` replace what was read, each certain: what
  `correct_line` evaluates, and a preview of it (`KestrowSales.Quoting.preview_line/3`).
  """
  @spec corrected_fields([LineField.t()], [Correction.t()]) :: [LineField.t()]
  def corrected_fields(fields, corrections), do: Enum.reduce(corrections, fields, &corrected/2)

  # An estimator's value replaces what was read, and is certain.
  defp corrected(correction, fields) do
    field = %LineField{
      attribute: correction.attribute,
      value: correction.value,
      confidence: 100,
      given_by: :estimator
    }

    case Enum.find_index(fields, &(&1.attribute == correction.attribute)) do
      nil -> List.insert_at(fields, -1, field)
      index -> List.replace_at(fields, index, field)
    end
  end

  defp approve(_command, nil), do: reject(:line_on_the_quote)

  defp approve(command, %QuoteLine{progress: :with_engineer} = line),
    do:
      emit(%LineApprovedByEngineer{
        quote_id: command.quote_id,
        line_id: line.line_id,
        note: command.note
      })

  defp approve(_command, _line), do: reject(:reviewed_when_referred)

  defp refuse(_command, nil), do: reject(:line_on_the_quote)

  defp refuse(command, %QuoteLine{progress: :with_engineer} = line),
    do:
      emit(%LineRejectedByEngineer{
        quote_id: command.quote_id,
        line_id: line.line_id,
        note: command.note
      })

  defp refuse(_command, _line), do: reject(:reviewed_when_referred)

  defp estimated(command) do
    emit(%InstallationEstimated{
      quote_id: command.quote_id,
      earliest_start: command.earliest_start,
      estimated_end: command.estimated_end,
      limited_by: command.limited_by,
      qualified_installers: command.qualified_installers,
      asked: command.asked
    })
  end

  defp asked_now(state),
    do:
      EstimateRequest.of(
        Enum.map(state.lines, & &1.evaluation),
        state.postcode,
        state.requested_from
      )

  defp line(state, line_id), do: Enum.find(state.lines, &(&1.line_id == line_id))

  defp checked(state, event), do: %{state | lines: Lines.put(state.lines, Lines.checked(event))}

  defp progressed(state, line_id, progress),
    do: %{state | lines: Lines.change(state.lines, line_id, &%{&1 | progress: progress})}
end
