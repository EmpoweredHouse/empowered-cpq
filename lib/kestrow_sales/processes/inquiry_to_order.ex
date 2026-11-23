defmodule KestrowSales.Processes.InquiryToOrder do
  @moduledoc """
  One run of Kestrow's sales: an inquiry, until its order is handed to field service, or the
  customer declines, or the quote lapses. It decides nothing; the engine measures the quotes
  against its promises.

  The second promise is about the customer's answer, accepted or declined. A quote that lapses
  breaks it: the quote's validity watch lets it lapse at the end of the same 14 days, just after
  the window closes, so a lapse is a quote nobody got an answer to.
  """

  use EhOsContract.Process,
    id: "kestrow-sales.inquiry_to_order",
    domain: KestrowSales.Domain,
    label: "Inquiry to order",
    accountable: :estimator

  alias KestrowSales.Contracts.Quoting

  @received %{
    quote_id: "q-1",
    reference: "KS-Q1A2B3",
    channel: :email,
    customer_name: "Harrowgate Construction Ltd",
    raw_text: "We need 12 FD60 double-leaf doorsets, 1800 wide."
  }

  correlate :quote_id

  stage :received, "Received", include: [{Quoting, :inquiry_received}]
  stage :prefilled, "Prefilled", include: [{Quoting, [:inquiry_read, :line_evaluated]}]

  stage :in_review, "In review",
    include: [
      {Quoting,
       [
         :line_referred_to_estimator,
         :line_referred_to_engineer,
         :information_requested,
         :line_corrected,
         :line_approved_by_engineer,
         :line_rejected_by_engineer
       ]}
    ]

  stage :priced, "Priced",
    include: [{Quoting, [:line_priced, :all_lines_priced, :installation_estimated]}]

  stage :sent, "Sent", include: [{Quoting, :sent_to_customer}]

  stage :accepted, "Accepted, declined or lapsed",
    include: [{Quoting, [:customer_accepted, :customer_declined, :lapsed]}]

  stage :handed_over, "Handed over", include: [{Quoting, :order_handed_over}]

  ends_on [:order_handed_over, :customer_declined, :lapsed]

  promise :priced_or_asked_within_four_hours do
    from :inquiry_received
    eventually :all_lines_priced
    or_else :information_requested
    within {4, :hour}
    waits_on [:inquiry_reader]
    source "Kestrow's sales desk: every inquiry gets a price or a question the same morning"
  end

  promise :answered_within_fourteen_days do
    from :sent_to_customer
    eventually :customer_accepted
    or_else :customer_declined
    within {14, :day}
    source "Kestrow's quotes are valid for 14 days, and an estimator chases each one to an answer"
  end

  scenario "priced without a person an hour after it arrived: kept",
    verdict: :satisfied,
    via: :eventually do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"
    given :all_lines_priced, %{quote_id: "q-1", total: 2_000_000}, at: "2026-11-24T09:01:00Z"
    promise :priced_or_asked_within_four_hours, at: "2026-11-24T14:00:00Z"
  end

  scenario "the customer asked for the fire rating three hours in: kept the other way",
    verdict: :satisfied,
    via: :or_else do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"

    given :information_requested,
          %{quote_id: "q-1", questions: ["What fire rating do the doors need?"]},
          at: "2026-11-24T12:00:00Z"

    promise :priced_or_asked_within_four_hours, at: "2026-11-24T14:00:00Z"
  end

  scenario "nothing by the fifth hour: broken", verdict: :violated do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"
    promise :priced_or_asked_within_four_hours, at: "2026-11-24T14:00:00Z"
  end

  scenario "still in the first hour: pending", verdict: :pending do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"
    promise :priced_or_asked_within_four_hours, at: "2026-11-24T09:30:00Z"
  end

  scenario "the reader was down and nobody priced it: not held against the desk",
    verdict: :suspended do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"
    outage :inquiry_reader, at: "2026-11-24T09:05:00Z"
    promise :priced_or_asked_within_four_hours, at: "2026-11-24T14:00:00Z"
  end

  scenario "accepted on the ninth day: kept", verdict: :satisfied, via: :eventually do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"

    given :sent_to_customer, %{quote_id: "q-1", valid_until: "2026-12-07"},
      at: "2026-11-24T15:00:00Z"

    given :customer_accepted,
          %{quote_id: "q-1", order_id: "0b0e6c1e-4c9e-4b8e-9d55-6f1d2b7a0c11"},
          at: "2026-12-03T10:00:00Z"

    promise :answered_within_fourteen_days, at: "2026-12-10T00:00:00Z"
  end

  scenario "declined on the second day: kept the other way",
    verdict: :satisfied,
    via: :or_else do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"

    given :sent_to_customer, %{quote_id: "q-1", valid_until: "2026-12-07"},
      at: "2026-11-24T15:00:00Z"

    given :customer_declined, %{quote_id: "q-1"}, at: "2026-11-26T10:00:00Z"
    promise :answered_within_fourteen_days, at: "2026-12-10T00:00:00Z"
  end

  scenario "lapsed with no answer: broken", verdict: :violated do
    given :inquiry_received, @received, at: "2026-11-24T09:00:00Z"

    given :sent_to_customer, %{quote_id: "q-1", valid_until: "2026-12-07"},
      at: "2026-11-24T15:00:00Z"

    given :lapsed, %{quote_id: "q-1"}, at: "2026-12-08T15:00:05Z"
    promise :answered_within_fourteen_days, at: "2026-12-10T00:00:00Z"
  end
end
