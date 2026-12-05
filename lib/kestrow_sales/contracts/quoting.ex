defmodule KestrowSales.Contracts.Quoting do
  @moduledoc """
  Quoting at Kestrow & Sons: an inquiry, read from the customer's own words, becomes a priced
  quote, is sent, answered, and handed to field service as an order.

  The handover is the one fact that leaves the application: the customer's acceptance records the
  order, `order_handed_over`, in the same decision, and the publication `order_handed_over`
  carries it to field service (`kestrow-sales.order_handed_over.v1`), which takes it from its
  inbox. Sales waits for no answer: it reads the order's progress from field service by its own
  order id, as the person who asks.

  The inquiry reader only reads; the catalogue's rules decide (`KestrowSales.Catalog.Rules`).
  A line nothing stops is priced without a person; a line with something missing, uncertain or
  incompatible goes to an estimator, and one whose only reasons are non-standard to an engineer.
  Every correction is checked by the same rules again. Sending a quote and the customer's answer
  are recorded, not sent: no mail leaves the application.

  The run from inquiry to order, and what is promised about it, is
  `KestrowSales.Processes.InquiryToOrder`.
  """

  use EhosContract.Contract,
    domain: KestrowSales.Domain,
    context: :quoting,
    id: "kestrow-sales.quoting"

  @leeds "We need 12 FD60 double-leaf doorsets, 1800 wide, with vision panels and panic bars, " <>
           "site in Leeds, needed by the end of January."

  @leeds_fields [
    %{attribute: "quantity", value: "12", confidence: 95, source: "12", given_by: :read},
    %{attribute: "fire_rating", value: "FD60", confidence: 95, source: "FD60", given_by: :read},
    %{
      attribute: "leaves",
      value: "double",
      confidence: 95,
      source: "double-leaf",
      given_by: :read
    },
    %{
      attribute: "width_mm",
      value: "1800",
      confidence: 90,
      source: "1800 wide",
      given_by: :read
    },
    %{
      attribute: "glazing",
      value: "vision_panel",
      confidence: 90,
      source: "with vision panels",
      given_by: :read
    },
    %{
      attribute: "hardware",
      value: "panic_bar",
      confidence: 90,
      source: "panic bars",
      given_by: :read
    }
  ]

  @vague_fields [
    %{attribute: "quantity", value: "10", confidence: 40, source: "about 10", given_by: :read},
    %{
      attribute: "glazing",
      value: "vision_panel",
      confidence: 40,
      source: "some with glass",
      given_by: :read
    }
  ]

  @clean %{
    catalogue_version: "2026-11-demo-2",
    family: "doorset",
    quantity: 12,
    configuration: [],
    reasons: [],
    components: [],
    required_qualifications: [],
    line_price: 2_000_000
  }

  @leeds_site %{
    site_address: "Unit 4, Kirkstall Works, Leeds",
    postcode: "LS4 2QB",
    requested_from: "2027-01-11",
    requested_to: "2027-01-29"
  }

  # What field service is asked for the clean line at the Leeds site: nothing needs crew time or
  # parts, since the clean evaluation names neither.
  @asked %{
    required_qualifications: [],
    install_hours: 0,
    parts_lead_days: 0,
    requested_from: "2027-01-11",
    postcode: "LS4 2QB"
  }

  @missing %{
    @clean
    | reasons: [
        %{
          kind: :missing,
          attribute: "fire_rating",
          question: "What fire rating do the doors need: none, FD30 or FD60?"
        }
      ],
      line_price: nil
  }

  @wide %{
    @clean
    | reasons: [%{kind: :non_standard, attribute: "width_mm", rule: "fd60_single_width"}]
  }

  @wide_and_uncertain %{
    @clean
    | reasons: [
        %{kind: :non_standard, attribute: "width_mm", rule: "fd60_single_width"},
        %{kind: :uncertain, attribute: "quantity", question: "Can you confirm the quantity?"}
      ],
      line_price: nil
  }

  @received %{
    reference: "KQ-0147",
    channel: :email,
    customer_name: "Harrowgate Construction Ltd",
    raw_text: @leeds
  }

  @read %{lines: [%{line_id: "line-1", family: "doorset", fields: @leeds_fields}]}

  aggregate :quote, "Quote, from the inquiry to the order" do
    identity :quote_id

    state do
      field :read_lines, {:list, :line_read}, default: []
      field :lines, {:list, :quote_line}, default: []
      field :site_confirmed, :boolean, default: false
      field :estimated, :boolean, default: false
      field :order_id, :id, optional: true
      field :reference, :code, optional: true
      field :customer_name, :string, optional: true
      field :site_address, :string, optional: true
      field :postcode, :string, optional: true
      field :requested_from, :date, optional: true
      field :requested_to, :date, optional: true
    end

    lifecycle do
      status :received, "Received"
      status :read, "Read"
      status :in_review, "In review"
      status :priced, "Priced"
      status :sent, "Sent"
      status :accepted, "Accepted"
      status :declined, "Declined", final: true
      status :expired, "Lapsed", final: true
      status :handed_over, "Handed over", final: true

      initial :received, on: :inquiry_received
      transition :received, :inquiry_read, :read
      transition [:read, :in_review], :line_referred_to_estimator, :in_review
      transition [:read, :in_review], :line_referred_to_engineer, :in_review
      transition [:read, :in_review], :all_lines_priced, :priced
      transition [:in_review, :priced], :line_corrected, :in_review
      transition :priced, :sent_to_customer, :sent
      transition :sent, :customer_accepted, :accepted
      transition :sent, :customer_declined, :declined
      transition :sent, :lapsed, :expired
      # The acceptance hands the order over in the same decision, so a quote passes through
      # accepted at once; a quote accepted before the handover was published may still stand
      # there, its order never handed over.
      transition [:sent, :accepted], :order_handed_over, :handed_over
    end

    invariant :received_once, "An inquiry is received once"

    invariant :checked_once,
              "The lines read from an inquiry are checked against the catalogue once"

    invariant :line_on_the_quote, "A line a person or a rule names is one of the quote's"

    invariant :priced_when_nothing_stops_it,
              "A line is priced once, when nothing stops it: no reason, or an engineer's approval of a line whose only reasons are non-standard"

    invariant :asked_while_a_line_waits,
              "The customer is asked for information only while a line waits for an estimator"

    invariant :reviewed_when_referred,
              "An engineer approves or rejects only a line referred to an engineer"

    invariant :open_until_sent, "A quote's lines and site change only until it is sent"

    invariant :estimated_when_priced_for_a_site,
              "An installation estimate is recorded for a priced quote whose site is confirmed"

    invariant :estimated_for_the_details_asked,
              "An installation estimate is recorded for the site and lines it was asked for"

    invariant :sent_when_ready,
              "A quote is sent once priced, with its site confirmed and an installation estimate for it"

    invariant :answered_once_sent,
              "A quote is accepted, declined or lapses once it is sent, and only once"

    command :receive_inquiry, "Receive an inquiry",
      by: [:estimator, :sample_data],
      emits: :inquiry_received,
      rejects: :received_once do
      field :channel, :channel
      field :customer_name, :string, label: "Who sent it"
      field :raw_text, :string, label: "The inquiry, as the customer wrote it"

      field :reference, :code,
        supplied_by: :host,
        label: "The quote's reference, the next of its sequence"
    end

    command :evaluate_lines, "Check the lines read against the catalogue",
      emits: :line_evaluated,
      rejects: :checked_once

    command :price_line, "Price a line",
      emits: [:line_priced, :all_lines_priced],
      rejects: [:line_on_the_quote, :priced_when_nothing_stops_it] do
      field :line_id, :id
    end

    command :refer_to_estimator, "Refer a line to an estimator",
      emits: :line_referred_to_estimator,
      rejects: :line_on_the_quote do
      field :line_id, :id
    end

    command :refer_to_engineer, "Refer a line to an engineer",
      emits: :line_referred_to_engineer,
      rejects: :line_on_the_quote do
      field :line_id, :id
    end

    command :correct_line, "Correct a line",
      by: [:estimator, :sample_data],
      emits: :line_corrected,
      rejects: [:line_on_the_quote, :open_until_sent, :corrects_known_fields],
      from: [:in_review, :priced],
      or_rejects: :open_until_sent do
      field :line_id, :id
      field :corrections, {:list, :correction}

      constraint :corrects_known_fields,
                 "A correction names one field of the line or more: its quantity, or an attribute of its product"
    end

    command :request_information, "Ask the customer for information",
      by: [:estimator, :sample_data],
      emits: :information_requested,
      rejects: [:asked_while_a_line_waits, :asks_something] do
      field :questions, {:list, :string}

      constraint :asks_something, "The customer is asked at least one question that is not blank"
    end

    command :approve_line, "Approve a non-standard line",
      by: [:engineer, :sample_data],
      emits: :line_approved_by_engineer,
      rejects: [:line_on_the_quote, :reviewed_when_referred] do
      field :line_id, :id
      field :note, :string, optional: true
    end

    command :reject_line, "Reject a non-standard line",
      by: :engineer,
      emits: :line_rejected_by_engineer,
      rejects: [:line_on_the_quote, :reviewed_when_referred] do
      field :line_id, :id
      field :note, :string, optional: true
    end

    command :confirm_site_details, "Confirm the site and the dates",
      by: [:estimator, :sample_data],
      emits: :site_details_confirmed,
      rejects: [:open_until_sent, :requested_in_order],
      from: [:received, :read, :in_review, :priced],
      or_rejects: :open_until_sent do
      field :site_address, :string
      field :postcode, :string
      field :requested_from, :date
      field :requested_to, :date

      constraint :requested_in_order,
                 "The installation is requested to end on or after the day it starts"
    end

    command :record_installation_estimate, "Record field service's installation estimate",
      by: [:estimator, :sample_data],
      emits: :installation_estimated,
      rejects: [:estimated_when_priced_for_a_site, :estimated_for_the_details_asked],
      from: :priced,
      or_rejects: :estimated_when_priced_for_a_site do
      field :earliest_start, :date
      field :estimated_end, :date
      field :limited_by, :limited_by
      field :qualified_installers, :integer

      field :asked, :estimate_asked,
        optional: true,
        label: "What field service was asked, which the quote's lines and site must still give"
    end

    command :send_quote, "Send the quote",
      by: [:estimator, :sample_data],
      emits: :sent_to_customer,
      rejects: :sent_when_ready,
      from: :priced,
      or_rejects: :sent_when_ready

    command :record_customer_acceptance,
            "Record the customer's acceptance, and hand the order to field service",
            by: [:estimator, :sample_data],
            emits: [:customer_accepted, :order_handed_over],
            rejects: :answered_once_sent,
            from: :sent,
            or_rejects: :answered_once_sent do
      field :order_id, :id, label: "The order field service will know it by"
    end

    command :record_customer_decline, "Record the customer's decline",
      by: [:estimator, :sample_data],
      emits: :customer_declined,
      rejects: :answered_once_sent,
      from: :sent,
      or_rejects: :answered_once_sent do
      field :note, :string, optional: true
    end

    command :expire_quote, "Let the quote lapse",
      emits: :lapsed,
      rejects: :answered_once_sent,
      from: :sent,
      or_rejects: :answered_once_sent

    event :inquiry_received, "Inquiry received" do
      field :reference, :code
      field :channel, :channel
      field :customer_name, :string
      field :raw_text, :string
    end

    event :inquiry_read, "Inquiry read", recorded_by: [:reading_assistant, :estimator] do
      field :lines, {:list, :line_read}
      field :site_hint, :string, optional: true
      field :needed_by, :date, optional: true

      field :requested_from_hint, :date,
        optional: true,
        label: "The first day the inquiry asks for"

      field :requested_to_hint, :date, optional: true, label: "The last day the inquiry asks for"

      field :contact_name, :string,
        optional: true,
        label: "Who wrote the inquiry, as they signed it"

      field :contact_role, :string,
        optional: true,
        label: "The role the writer signed with, under their name"
    end

    event :line_evaluated, "Line checked against the catalogue" do
      field :line_id, :id
      field :fields, {:list, :line_field}
      field :evaluation, :evaluation
    end

    event :line_referred_to_estimator, "Line referred to an estimator" do
      field :line_id, :id
      field :reasons, {:list, :reason}
    end

    event :line_referred_to_engineer, "Line referred to an engineer" do
      field :line_id, :id
      field :reasons, {:list, :reason}
    end

    event :information_requested, "Information requested of the customer" do
      field :questions, {:list, :string}
    end

    event :line_corrected, "Line corrected" do
      field :line_id, :id
      field :fields, {:list, :line_field}
      field :evaluation, :evaluation
    end

    event :line_approved_by_engineer, "Line approved by an engineer" do
      field :line_id, :id
      field :note, :string, optional: true
    end

    event :line_rejected_by_engineer, "Line rejected by an engineer" do
      field :line_id, :id
      field :note, :string, optional: true
    end

    event :line_priced, "Line priced" do
      field :line_id, :id
      field :line_price, :money
    end

    event :all_lines_priced, "Quote priced" do
      field :total, :money
    end

    event :site_details_confirmed, "Site and dates confirmed" do
      field :site_address, :string
      field :postcode, :string
      field :requested_from, :date
      field :requested_to, :date
    end

    event :installation_estimated, "Installation estimated, unconfirmed",
      depends_on: :field_service do
      field :earliest_start, :date
      field :estimated_end, :date
      field :limited_by, :limited_by
      field :qualified_installers, :integer
      field :asked, :estimate_asked, optional: true
    end

    event :sent_to_customer, "Quote sent" do
      field :valid_until, :date
    end

    event :customer_accepted, "Quote accepted by the customer" do
      field :order_id, :id
    end

    event :customer_declined, "Quote declined by the customer" do
      field :note, :string, optional: true
    end

    event :lapsed, "Quote lapsed unanswered"

    # The order as field service takes it, which the publication `order_handed_over` carries. Every
    # field but the id is optional only for the rows recorded before the handover was published,
    # which held the id and field service's number alone: every handover since carries them all.
    event :order_handed_over, "Order handed over to field service" do
      field :order_id, :id

      field :order_reference, :code,
        optional: true,
        label:
          "Field service's number of the order, recorded only before the handover was published"

      field :quote_reference, :code, optional: true
      field :customer_name, :string, optional: true
      field :site_address, :string, optional: true
      field :postcode, :string, optional: true
      field :requested_from, :date, optional: true
      field :requested_to, :date, optional: true
      field :lines, {:list, :order_line}, optional: true
    end
  end

  publish :order_handed_over,
    version: 1,
    from: :order_handed_over,
    fields: [
      :order_id,
      :quote_reference,
      :customer_name,
      :site_address,
      :postcode,
      :requested_from,
      :requested_to,
      :lines
    ],
    idempotent_on: [:order_id]

  effect :read_inquiry, "Read an inquiry into the fields of its lines",
    handles: :inquiry_received,
    calls: {:inquiry_reader, :read_inquiry},
    idempotency: [key: :event_id, owner: :self] do
    constraint :reads_never_judges,
               "The reader records what the customer wrote, with how sure it is and the words it read it from, and leaves what they did not write empty; it never prices or judges a line"
  end

  policy :check_what_was_read, "Whenever an inquiry is read, its lines are checked",
    handles: :inquiry_read,
    issues: :evaluate_lines

  policy :route_line, "Whenever a line is checked, it goes where its reasons send it",
    handles: [
      :line_evaluated,
      :line_corrected,
      :line_approved_by_engineer,
      :line_rejected_by_engineer
    ],
    issues: [:price_line, :refer_to_estimator, :refer_to_engineer] do
    constraint :priced_without_a_person, "A line with no reason is priced without a person"

    constraint :estimator_settles_what_the_customer_left_open,
               "A line with something missing, uncertain or incompatible goes to an estimator"

    constraint :engineer_reviews_non_standard,
               "A line whose only reasons are non-standard goes to an engineer"

    constraint :approved_line_priced, "A line an engineer approves is priced"

    constraint :rejected_line_back_to_estimator,
               "A line an engineer rejects goes back to an estimator"
  end

  process_manager :quote_validity, "A sent quote, until it is answered or lapses" do
    correlate :quote_id

    starts_on :sent_to_customer, sets: :validity_ends
    on :customer_accepted, cancels: :validity_ends
    on :customer_declined, cancels: :validity_ends

    timer :validity_ends, "End of the quote's validity",
      wait: {14, :day},
      issues: :expire_quote

    ends_on :lapsed
    ends_on :customer_accepted
    ends_on :customer_declined
  end

  read_model :quotes, "Quotes",
    projects: [
      :inquiry_received,
      :inquiry_read,
      :line_evaluated,
      :line_referred_to_estimator,
      :line_referred_to_engineer,
      :information_requested,
      :line_corrected,
      :line_approved_by_engineer,
      :line_rejected_by_engineer,
      :line_priced,
      :all_lines_priced,
      :site_details_confirmed,
      :installation_estimated,
      :sent_to_customer,
      :customer_accepted,
      :customer_declined,
      :lapsed,
      :order_handed_over
    ],
    table: "kestrow_sales_quotes",
    key: :quote_id do
    field :quote_id, :id
    field :reference, :code
    field :status, :quote_status
    field :channel, :channel
    field :customer_name, :string
    field :raw_text, :string
    field :received_at, :timestamp
    field :site_hint, :string, optional: true
    field :needed_by, :date, optional: true
    field :requested_from_hint, :date, optional: true
    field :requested_to_hint, :date, optional: true
    field :contact_name, :string, optional: true
    field :contact_role, :string, optional: true
    field :read_at, :timestamp, optional: true
    field :read_by, :reader, optional: true
    field :lines, {:list, :quote_line}
    field :route, :route, optional: true
    field :questions_asked, {:list, :string}
    field :total, :money, optional: true
    field :priced_at, :timestamp, optional: true, label: "When it was first priced"

    field :information_requested_at, :timestamp,
      optional: true,
      label: "When the customer was first asked for information"

    field :answered_at, :timestamp,
      optional: true,
      label: "When the customer accepted or declined"

    field :site_address, :string, optional: true
    field :site_confirmed_at, :timestamp, optional: true
    field :postcode, :string, optional: true
    field :requested_from, :date, optional: true
    field :requested_to, :date, optional: true
    field :earliest_start, :date, optional: true
    field :estimated_end, :date, optional: true
    field :limited_by, :limited_by, optional: true
    field :qualified_installers, :integer, optional: true
    field :estimated_at, :timestamp, optional: true
    field :sent_at, :timestamp, optional: true
    field :valid_until, :date, optional: true
    field :order_id, :id, optional: true
    field :order_reference, :code, optional: true
    field :handed_over_at, :timestamp, optional: true
    field :decline_note, :string, optional: true
    field :handover, :handover
  end

  query :pipeline, "The pipeline: quotes by status, a page at a time",
    reads: :quotes,
    by: [:estimator, :engineer] do
    param :status, :quote_status, optional: true
    param :limit, :integer, optional: true, label: "How many quotes, 200 unless said, 500 at most"
    param :before, :timestamp, optional: true, label: "The quotes received before: the next page"

    param :since, :timestamp,
      optional: true,
      label: "The quotes received, sent or answered since, however many"
  end

  query :quote_detail, "A quote, with its lines, reasons, price, estimate and handover",
    reads: :quotes,
    by: [:estimator, :engineer],
    returns: :one do
    param :quote_id, :id
  end

  scenario "an estimator receives an inquiry by email" do
    command :receive_inquiry, %{
      channel: :email,
      customer_name: "Harrowgate Construction Ltd",
      raw_text: @leeds,
      reference: "KQ-0147"
    }

    expect :inquiry_received, %{channel: :email, reference: "KQ-0147"}
  end

  scenario "an inquiry is not received twice under one quote" do
    given :inquiry_received, @received

    command :receive_inquiry, %{
      channel: :whatsapp,
      customer_name: "Someone else",
      raw_text: "Hi",
      reference: "KQ-0148"
    }

    rejected :received_once
  end

  scenario "the reading assistant records what it read" do
    actor :reading_assistant
    given :inquiry_received, @received

    record :inquiry_read,
           Map.merge(@read, %{
             site_hint: "Leeds",
             needed_by: "2027-01-31",
             requested_from_hint: "2027-01-11",
             requested_to_hint: "2027-01-29",
             contact_name: "Joanne Pryce"
           })

    expect :inquiry_read
  end

  scenario "a line read in full is checked, and the rules complete it" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    command :evaluate_lines
    expect :line_evaluated, %{line_id: "line-1"}
  end

  scenario "two lines read under one id are both checked, each under an id of its own" do
    given :inquiry_received, @received

    given :inquiry_read, %{
      lines: [
        %{line_id: "line-1", family: "doorset", fields: @leeds_fields},
        %{line_id: "line-1", family: "doorset", fields: @leeds_fields}
      ]
    }

    command :evaluate_lines
    expect :line_evaluated, %{line_id: "line-1"}
    expect :line_evaluated, %{line_id: "line-2"}
  end

  scenario "a line read is checked once" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    command :evaluate_lines
    rejected :checked_once
  end

  scenario "the only line priced prices the quote" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    command :price_line, %{line_id: "line-1"}
    expect :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    expect :all_lines_priced, %{total: 2_000_000}
  end

  scenario "a line approved by an engineer prices the quote" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    given :line_approved_by_engineer, %{line_id: "line-1"}
    command :price_line, %{line_id: "line-1"}
    expect :all_lines_priced, %{total: 2_000_000}
  end

  scenario "a line with an open reason is not priced" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    command :price_line, %{line_id: "line-1"}
    rejected :priced_when_nothing_stops_it
  end

  scenario "a line that is not on the quote is not priced" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    command :price_line, %{line_id: "line-9"}
    rejected :line_on_the_quote
  end

  scenario "a line with something missing goes to an estimator, with what to ask" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    command :refer_to_estimator, %{line_id: "line-1"}
    expect :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}
  end

  scenario "a line an engineer rejected goes back to an estimator" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    given :line_rejected_by_engineer, %{line_id: "line-1"}
    command :refer_to_estimator, %{line_id: "line-1"}
    expect :line_referred_to_estimator, %{line_id: "line-1"}
  end

  scenario "a non-standard line goes to an engineer" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    command :refer_to_engineer, %{line_id: "line-1"}
    expect :line_referred_to_engineer, %{line_id: "line-1"}
  end

  scenario "a corrected line goes to an engineer again" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    given :line_corrected, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    command :refer_to_engineer, %{line_id: "line-1"}
    expect :line_referred_to_engineer, %{line_id: "line-1"}
  end

  scenario "an estimator's answers are checked by the same rules" do
    given :inquiry_received, @received

    given :inquiry_read, %{
      lines: [%{line_id: "line-1", family: "doorset", fields: @vague_fields}]
    }

    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}

    command :correct_line, %{
      line_id: "line-1",
      corrections: [
        %{attribute: "fire_rating", value: "FD30"},
        %{attribute: "quantity", value: "10"}
      ]
    }

    expect :line_corrected, %{line_id: "line-1"}
  end

  scenario "an estimator reopens a priced quote by correcting it" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}

    command :correct_line, %{
      line_id: "line-1",
      corrections: [%{attribute: "quantity", value: "14"}]
    }

    expect :line_corrected, %{line_id: "line-1"}
  end

  scenario "a correction names only the line's own fields" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}

    command :correct_line, %{
      line_id: "line-1",
      corrections: [%{attribute: "colour", value: "red"}]
    }

    rejected :corrects_known_fields
  end

  scenario "a correction that names no field does not reopen a priced quote" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    command :correct_line, %{line_id: "line-1", corrections: []}
    rejected :corrects_known_fields
  end

  scenario "a line of a product the catalogue does not have is not corrected" do
    given :inquiry_received, @received
    given :inquiry_read, %{lines: [%{line_id: "line-1", family: "door", fields: @vague_fields}]}

    given :line_evaluated, %{
      line_id: "line-1",
      fields: @vague_fields,
      evaluation: %{
        @missing
        | family: "door",
          reasons: [%{kind: :incompatible, rule: "family_not_in_catalogue"}]
      }
    }

    given :line_referred_to_estimator, %{
      line_id: "line-1",
      reasons: [%{kind: :incompatible, rule: "family_not_in_catalogue"}]
    }

    command :correct_line, %{
      line_id: "line-1",
      corrections: [%{attribute: "quantity", value: "4"}]
    }

    rejected :corrects_known_fields
  end

  scenario "a sent quote is not corrected" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :sent_to_customer, %{valid_until: "2026-12-07"}

    command :correct_line, %{
      line_id: "line-1",
      corrections: [%{attribute: "quantity", value: "14"}]
    }

    rejected :open_until_sent
  end

  scenario "a line that is not on the quote is not corrected" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}

    command :correct_line, %{
      line_id: "line-2",
      corrections: [%{attribute: "quantity", value: "4"}]
    }

    rejected :line_on_the_quote
  end

  scenario "an estimator asks the customer what a line is missing" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}
    command :request_information, %{questions: ["What fire rating do the doors need?"]}
    expect :information_requested
  end

  scenario "the customer is not asked nothing" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}
    command :request_information, %{questions: []}
    rejected :asks_something
  end

  scenario "the customer is not asked a blank question" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}
    command :request_information, %{questions: [" ", ""]}
    rejected :asks_something
  end

  scenario "nothing is asked of the customer while no line waits for an estimator" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    command :request_information, %{questions: ["Anything else?"]}
    rejected :asked_while_a_line_waits
  end

  scenario "an engineer approves a non-standard line" do
    actor :engineer
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    command :approve_line, %{line_id: "line-1", note: "1150 is fine with the 54 mm leaf"}
    expect :line_approved_by_engineer, %{line_id: "line-1"}
  end

  scenario "an engineer rejects a non-standard line" do
    actor :engineer
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    command :reject_line, %{line_id: "line-1"}
    expect :line_rejected_by_engineer, %{line_id: "line-1"}
  end

  scenario "an engineer reviews only a line referred to an engineer" do
    actor :engineer
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    given :line_referred_to_estimator, %{line_id: "line-1", reasons: @missing.reasons}
    command :approve_line, %{line_id: "line-1"}
    rejected :reviewed_when_referred
  end

  scenario "an engineer reviews only a line of the quote" do
    actor :engineer
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    given :line_referred_to_engineer, %{line_id: "line-1", reasons: @wide.reasons}
    command :reject_line, %{line_id: "line-7"}
    rejected :line_on_the_quote
  end

  scenario "an estimator confirms the site" do
    given :inquiry_received, @received

    command :confirm_site_details, %{
      site_address: "Unit 4, Kirkstall Works, Leeds",
      postcode: "LS4 2QB",
      requested_from: "2027-01-11",
      requested_to: "2027-01-29"
    }

    expect :site_details_confirmed, %{postcode: "LS4 2QB"}
  end

  scenario "an installation does not end before it starts" do
    given :inquiry_received, @received

    command :confirm_site_details, %{
      site_address: "Unit 4, Kirkstall Works, Leeds",
      postcode: "LS4 2QB",
      requested_from: "2027-01-29",
      requested_to: "2027-01-11"
    }

    rejected :requested_in_order
  end

  scenario "an estimator records field service's estimate for a priced quote" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}

    given :site_details_confirmed, %{
      site_address: "Unit 4, Kirkstall Works, Leeds",
      postcode: "LS4 2QB",
      requested_from: "2027-01-11",
      requested_to: "2027-01-29"
    }

    command :record_installation_estimate, %{
      earliest_start: "2027-01-11",
      estimated_end: "2027-01-15",
      limited_by: :parts,
      qualified_installers: 3
    }

    expect :installation_estimated
  end

  scenario "an estimate asked for the quote's site and lines as they stand is recorded" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :site_details_confirmed, @leeds_site

    command :record_installation_estimate, %{
      earliest_start: "2027-01-11",
      estimated_end: "2027-01-15",
      limited_by: :parts,
      qualified_installers: 3,
      asked: @asked
    }

    expect :installation_estimated, %{asked: @asked}
  end

  scenario "an estimate asked for a site that changed since is not recorded" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :site_details_confirmed, %{@leeds_site | postcode: "LS9 8AG"}

    command :record_installation_estimate, %{
      earliest_start: "2027-01-11",
      estimated_end: "2027-01-15",
      limited_by: :parts,
      qualified_installers: 3,
      asked: @asked
    }

    rejected :estimated_for_the_details_asked
  end

  scenario "no estimate before the site is confirmed" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}

    command :record_installation_estimate, %{
      earliest_start: "2027-01-11",
      estimated_end: "2027-01-15",
      limited_by: :crew,
      qualified_installers: 1
    }

    rejected :estimated_when_priced_for_a_site
  end

  scenario "a priced quote with its site and estimate is sent" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}

    given :site_details_confirmed, %{
      site_address: "Unit 4, Kirkstall Works, Leeds",
      postcode: "LS4 2QB",
      requested_from: "2027-01-11",
      requested_to: "2027-01-29"
    }

    given :installation_estimated, %{
      earliest_start: "2027-01-11",
      estimated_end: "2027-01-15",
      limited_by: :parts,
      qualified_installers: 3
    }

    command :send_quote
    expect :sent_to_customer
  end

  scenario "a quote with no installation estimate is not sent" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    command :send_quote
    rejected :sent_when_ready
  end

  scenario "the customer accepts a sent quote" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :site_details_confirmed, @leeds_site
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    command :record_customer_acceptance, %{order_id: "0b0e6c1e-4c9e-4b8e-9d55-6f1d2b7a0c11"}
    expect :customer_accepted
  end

  scenario "an accepted quote is handed to field service as its order" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :site_details_confirmed, @leeds_site
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    command :record_customer_acceptance, %{order_id: "0b0e6c1e-4c9e-4b8e-9d55-6f1d2b7a0c11"}

    expect :order_handed_over, %{
      order_id: "0b0e6c1e-4c9e-4b8e-9d55-6f1d2b7a0c11",
      quote_reference: "KQ-0147",
      customer_name: "Harrowgate Construction Ltd",
      postcode: "LS4 2QB"
    }
  end

  scenario "the customer declines a sent quote" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    command :record_customer_decline, %{note: "Went with a local joiner"}
    expect :customer_declined
  end

  scenario "a sent quote nobody answered lapses" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    command :expire_quote
    expect :lapsed
  end

  scenario "a quote is answered once" do
    given :inquiry_received, @received
    given :inquiry_read, @read
    given :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    given :line_priced, %{line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{total: 2_000_000}
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    given :customer_declined
    command :record_customer_acceptance, %{order_id: "0b0e6c1e-4c9e-4b8e-9d55-6f1d2b7a0c11"}
    rejected :answered_once_sent
  end

  scenario "a line nothing stops is priced without a person",
    illustrates: :priced_without_a_person do
    target :route_line
    on :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @clean}
    issues :price_line, %{line_id: "line-1"}
  end

  scenario "a line with something missing goes to an estimator",
    illustrates: :estimator_settles_what_the_customer_left_open do
    target :route_line
    on :line_evaluated, %{line_id: "line-1", fields: @vague_fields, evaluation: @missing}
    issues :refer_to_estimator, %{line_id: "line-1"}
  end

  scenario "a non-standard line that is also uncertain goes to an estimator first",
    illustrates: :estimator_settles_what_the_customer_left_open do
    target :route_line

    on :line_corrected, %{
      line_id: "line-1",
      fields: @vague_fields,
      evaluation: @wide_and_uncertain
    }

    issues :refer_to_estimator, %{line_id: "line-1"}
  end

  scenario "a line only non-standard goes to an engineer",
    illustrates: :engineer_reviews_non_standard do
    target :route_line
    on :line_evaluated, %{line_id: "line-1", fields: @leeds_fields, evaluation: @wide}
    issues :refer_to_engineer, %{line_id: "line-1"}
  end

  scenario "a line an engineer approves is priced", illustrates: :approved_line_priced do
    target :route_line
    on :line_approved_by_engineer, %{line_id: "line-1"}
    issues :price_line, %{line_id: "line-1"}
  end

  scenario "a line an engineer rejects goes back to an estimator",
    illustrates: :rejected_line_back_to_estimator do
    target :route_line
    on :line_rejected_by_engineer, %{line_id: "line-1", note: "Not at 1150 in FD60"}
    issues :refer_to_estimator, %{line_id: "line-1"}
  end

  scenario "an inquiry read is checked" do
    target :check_what_was_read
    on :inquiry_read, @read
    issues :evaluate_lines
  end

  scenario "a quote nobody answers in its validity lapses" do
    target :quote_validity
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    on :validity_ends
    issues :expire_quote
  end

  scenario "an accepted quote no longer lapses" do
    target :quote_validity
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    on :customer_accepted, %{order_id: "0b0e6c1e-4c9e-4b8e-9d55-6f1d2b7a0c11"}
    cancels :validity_ends
  end

  scenario "a declined quote no longer lapses" do
    target :quote_validity
    given :sent_to_customer, %{valid_until: "2026-12-07"}
    on :customer_declined
    cancels :validity_ends
  end

  scenario "the pipeline shows the quotes in review" do
    given :inquiry_received, Map.put(@received, :quote_id, "quote-leeds")

    given :inquiry_received,
          Map.merge(@received, %{quote_id: "quote-vague", reference: "KQ-0148"})

    given :line_evaluated, %{
      quote_id: "quote-vague",
      line_id: "line-1",
      fields: @vague_fields,
      evaluation: @missing
    }

    given :line_referred_to_estimator, %{
      quote_id: "quote-vague",
      line_id: "line-1",
      reasons: @missing.reasons
    }

    query :pipeline, %{status: :in_review}
    answers [%{quote_id: "quote-vague", reference: "KQ-0148", status: :in_review}]
  end

  scenario "a quote's detail shows its priced line and its total" do
    given :inquiry_received, Map.put(@received, :quote_id, "quote-leeds")

    given :line_evaluated, %{
      quote_id: "quote-leeds",
      line_id: "line-1",
      fields: @leeds_fields,
      evaluation: @clean
    }

    given :line_priced, %{quote_id: "quote-leeds", line_id: "line-1", line_price: 2_000_000}
    given :all_lines_priced, %{quote_id: "quote-leeds", total: 2_000_000}
    query :quote_detail, %{quote_id: "quote-leeds"}
    answers %{quote_id: "quote-leeds", status: :priced, total: 2_000_000, handover: :not_due}
  end

  # What an AI assistant sees of quoting: only receiving an inquiry, which the person confirms
  # (the domain says so for every command). The pipeline and a quote's detail stay hidden, since
  # their rows hold the customer's name, the inquiry's words, its writer's name and the prices;
  # the other commands need a quote the assistant cannot read.
  @behaviour EhosContract.Assistant

  alias EhosContract.Assistant.Capability

  @impl EhosContract.Assistant
  def exposure(%Capability{name: :receive_inquiry}), do: :listed
  def exposure(%Capability{}), do: :hidden

  @impl EhosContract.Assistant
  def guidance(%Capability{name: :receive_inquiry}),
    do:
      "Use when the person gives you a customer's inquiry, as received by email or WhatsApp, " <>
        "to start a quote. Pass the customer's words exactly as they wrote them: do not " <>
        "summarise, correct or translate them. Ask which channel it came by and which customer, " <>
        "the company, sent it if the person has not said. Sending the same inquiry again opens " <>
        "a second quote."

  def guidance(%Capability{}), do: nil
end
