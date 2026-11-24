defmodule KestrowSales.Quoting.WeeksTest do
  use ExUnit.Case, async: true

  import KestrowSales.Factories

  alias KestrowSales.Domain.Values.Reason
  alias KestrowSales.Quoting.Weeks

  # Monday 23 November 2026, and the week after it.
  @monday ~D[2026-11-23]
  @received ~U[2026-11-24 08:31:00.000000Z]
  @now ~U[2026-12-01 12:00:00.000000Z]

  test "count each quote in the week of what it is about, and every week from the first" do
    sent = DateTime.add(@received, 7, :day)

    quote =
      build(:accepted_quote,
        received_at: @received,
        route: :estimator,
        priced_at: DateTime.add(@received, 2, :hour),
        sent_at: sent,
        answered_at: DateTime.add(sent, 1, :hour),
        total: 3_075_072,
        lines: [line_referred_with([:missing, :uncertain])]
      )

    assert Weeks.weeks([quote], @monday, @now) == [
             %{
               empty(@monday)
               | received: 1,
                 through_estimator: 1,
                 answered_in_time: 1,
                 referred_for: %{missing: 1, uncertain: 1, incompatible: 0, non_standard: 0}
             },
             %{
               empty(Date.add(@monday, 7))
               | sent: 1,
                 sent_value: 3_075_072,
                 accepted: 1,
                 accepted_value: 3_075_072
             }
           ]
  end

  test "keep the promise to price or ask within four hours, break it, or leave it due" do
    quotes = [
      row(priced_at: DateTime.add(@received, 4, :hour)),
      row(information_requested_at: DateTime.add(@received, 5, :hour)),
      row(received_at: DateTime.add(@now, -1, :hour)),
      row([])
    ]

    figures =
      quotes
      |> Weeks.weeks(@monday, @now)
      |> Enum.map(&{&1.answered_in_time, &1.answered_late, &1.answer_due})

    assert figures == [{1, 2, 0}, {0, 0, 1}]
  end

  test "count a lapsed quote in the week its 14 days ended, and a declined one when it was" do
    sent = DateTime.add(@received, -10, :day)

    quotes = [
      row(status: :expired, sent_at: sent),
      row(status: :declined, sent_at: sent, answered_at: @received)
    ]

    assert quotes |> Weeks.weeks(@monday, @now) |> Enum.map(&{&1.lapsed, &1.declined}) ==
             [{1, 1}, {0, 0}]
  end

  test "count a line once for each kind of reason, however many of its attributes had it" do
    quote =
      row(lines: [line_referred_with([:uncertain, :missing, :missing, :missing, :uncertain])])

    assert [week, _next] = Weeks.weeks([quote], @monday, @now)

    assert week.referred_for == %{missing: 1, uncertain: 1, incompatible: 0, non_standard: 0}
  end

  test "a quote counts in the week of its London day" do
    # 23:30 UTC on Sunday 6 June 2027 is 00:30 on Monday 7 June in London.
    quote = row(received_at: ~U[2027-06-06 23:30:00.000000Z])
    weeks = Weeks.weeks([quote], ~D[2027-05-31], ~U[2027-06-08 12:00:00.000000Z])

    assert Enum.map(weeks, &{&1.week, &1.received}) == [{~D[2027-05-31], 0}, {~D[2027-06-07], 1}]
  end

  defp row(changes), do: build(:accepted_quote, [received_at: @received] ++ changes)

  defp line_referred_with(kinds),
    do: %{build(:quote_line) | referred_with: Enum.map(kinds, &%Reason{kind: &1})}

  defp empty(monday), do: Weeks.weeks([], monday, DateTime.new!(monday, ~T[12:00:00])) |> hd()
end
