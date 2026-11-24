defmodule KestrowSales.Quoting.Weeks do
  @moduledoc """
  The dashboard's weeks, folded from the quotes the pipeline answers: pure, so a page's figures
  are those of the rows it is given.

  A week starts on a Monday, by the London day of each time (`KestrowSales.Clock.date/1`). Each
  figure is counted in the week of the time it is about:

  - by when the inquiry was **received**: `received`; by route, `without_a_person`,
    `through_estimator` and `through_engineer` (a quote counts once its route is known); the
    lines referred to a person with each kind of reason, `referred_for`; and the promise to price
    or ask within four hours, `answered_in_time`, `answered_late` (late, or still unanswered
    past its four hours) and `answer_due` (unanswered, within its four hours). A reader's outage,
    which suspends the promise, is not counted here: the engine's report says it.
  - by when it was **sent**: `sent` and `sent_value`;
  - by when the customer **answered**: `accepted`, `accepted_value` and `declined`; a quote that
    lapsed counts as `lapsed` in the week its 14 days ended.
  """

  alias KestrowSales.Clock

  @four_hours 4 * 60 * 60
  @validity_days 14
  @reason_kinds KestrowSales.Domain.members(:reason_kind) |> Keyword.keys()

  @typedoc "One week's figures; the values are pence."
  @type week :: %{
          week: Date.t(),
          received: non_neg_integer(),
          without_a_person: non_neg_integer(),
          through_estimator: non_neg_integer(),
          through_engineer: non_neg_integer(),
          referred_for: %{atom() => non_neg_integer()},
          answered_in_time: non_neg_integer(),
          answered_late: non_neg_integer(),
          answer_due: non_neg_integer(),
          sent: non_neg_integer(),
          sent_value: non_neg_integer(),
          accepted: non_neg_integer(),
          accepted_value: non_neg_integer(),
          declined: non_neg_integer(),
          lapsed: non_neg_integer()
        }

  @doc "The weeks from the week of `from` to the week of `now`, from `quotes`."
  @spec weeks([struct()], Date.t(), DateTime.t()) :: [week()]
  def weeks(quotes, from, now) do
    mondays = mondays(monday(from), monday(Clock.date(now)))
    empty = Map.new(mondays, &{&1, empty(&1)})

    quotes
    |> Enum.flat_map(&counts(&1, now))
    |> Enum.reduce(empty, fn {week, count}, weeks ->
      if Map.has_key?(weeks, week), do: Map.update!(weeks, week, count), else: weeks
    end)
    |> Map.values()
    |> Enum.sort_by(& &1.week, Date)
  end

  defp counts(quote, now) do
    received = week_of(quote.received_at)

    [
      {received, &add(&1, :received, 1)},
      {received, route(quote.route)},
      {received, promise(quote, now)},
      {received, &referred(&1, quote.lines)}
    ] ++ sent(quote) ++ answered(quote)
  end

  defp route(:auto), do: &add(&1, :without_a_person, 1)
  defp route(:estimator), do: &add(&1, :through_estimator, 1)
  defp route(:engineer), do: &add(&1, :through_engineer, 1)
  defp route(nil), do: & &1

  defp promise(quote, now) do
    due = DateTime.add(quote.received_at, @four_hours)

    case first([quote.priced_at, quote.information_requested_at]) do
      nil -> unanswered(DateTime.compare(now, due))
      answered -> answered_by(DateTime.compare(answered, due))
    end
  end

  defp unanswered(:gt), do: &add(&1, :answered_late, 1)
  defp unanswered(_within), do: &add(&1, :answer_due, 1)

  defp answered_by(:gt), do: &add(&1, :answered_late, 1)
  defp answered_by(_in_time), do: &add(&1, :answered_in_time, 1)

  # A line counts once for each kind of reason it was referred with, however many attributes had it.
  defp referred(week, lines) do
    kinds = Enum.flat_map(lines, fn line -> Enum.uniq_by(line.referred_with || [], & &1.kind) end)

    referred_for =
      Enum.reduce(kinds, week.referred_for, &Map.update(&2, &1.kind, 1, fn n -> n + 1 end))

    %{week | referred_for: referred_for}
  end

  defp sent(%{sent_at: nil}), do: []

  defp sent(quote),
    do: [{week_of(quote.sent_at), &(&1 |> add(:sent, 1) |> add(:sent_value, quote.total || 0))}]

  defp answered(%{status: :expired, sent_at: sent_at}) when sent_at != nil,
    do: [{week_of(DateTime.add(sent_at, @validity_days, :day)), &add(&1, :lapsed, 1)}]

  defp answered(%{answered_at: nil}), do: []

  defp answered(%{status: :declined} = quote),
    do: [{week_of(quote.answered_at), &add(&1, :declined, 1)}]

  defp answered(quote) do
    [
      {week_of(quote.answered_at),
       &(&1 |> add(:accepted, 1) |> add(:accepted_value, quote.total || 0))}
    ]
  end

  defp first(times) do
    case Enum.reject(times, &is_nil/1) do
      [] -> nil
      given -> Enum.min(given, DateTime)
    end
  end

  defp add(week, figure, amount), do: Map.update!(week, figure, &(&1 + amount))

  defp empty(monday) do
    %{
      week: monday,
      received: 0,
      without_a_person: 0,
      through_estimator: 0,
      through_engineer: 0,
      referred_for: Map.new(@reason_kinds, &{&1, 0}),
      answered_in_time: 0,
      answered_late: 0,
      answer_due: 0,
      sent: 0,
      sent_value: 0,
      accepted: 0,
      accepted_value: 0,
      declined: 0,
      lapsed: 0
    }
  end

  defp week_of(%DateTime{} = time), do: time |> Clock.date() |> monday()

  defp monday(date), do: Date.beginning_of_week(date, :monday)

  defp mondays(first, last) do
    first
    |> Stream.iterate(&Date.add(&1, 7))
    |> Enum.take_while(&(Date.compare(&1, last) != :gt))
  end
end
