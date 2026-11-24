defmodule KestrowSalesWeb.Dashboard do
  @moduledoc """
  The dashboard of the Sales design, "How quoting is going": twelve weeks to now, every figure
  from the log alone, the weeks `KestrowSales.Quoting.weeks/2` folds and the quotes the pipeline
  answers (docs/quoting.md, "Decisions"). A week the log holds nothing for is drawn empty: no
  column, no dot, "–" for its share and median, as a share of nothing is. Pure: it shapes the
  figures and the charts' geometry, in the design's coordinates (columns 24 px in bands of 50,
  a 228 px plot above a baseline at 236).
  """

  alias KestrowSales.Clock
  alias KestrowSalesWeb.Format

  @four_hours 4 * 3600
  @kinds [
    missing: "Missing",
    uncertain: "Uncertain",
    non_standard: "Non-standard",
    incompatible: "Incompatible"
  ]

  @doc "The Monday twelve weeks before `now`'s, which the log's weeks are read from."
  @spec from(DateTime.t()) :: Date.t()
  def from(now), do: now |> Clock.date() |> Date.beginning_of_week(:monday) |> Date.add(-77)

  @doc """
  Everything the page draws, from the log's `weeks` and the `quotes` of the pipeline, at `now`.
  """
  @spec build([map()], [struct()], DateTime.t()) :: map()
  def build(log_weeks, quotes, now) do
    from = from(now)
    log = Map.new(log_weeks, &{&1.week, &1})
    # The quotes received in the twelve weeks, as the weeks count `received`.
    received = Enum.filter(quotes, &(Date.compare(Clock.date(&1.received_at), from) != :lt))

    weeks =
      from
      |> Stream.iterate(&Date.add(&1, 7))
      |> Enum.take(12)
      |> Enum.with_index()
      |> Enum.map(fn {monday, i} -> week(monday, i, Map.get(log, monday), received) end)

    totals(weeks, log_weeks, received)
    |> Map.merge(%{weeks: weeks, now: now})
    |> charts()
  end

  defp week(monday, i, figures, quotes) do
    figures = figures || %{received: 0, without_a_person: 0, answered_late: 0, answer_due: 0}
    dots = dots(monday, i, quotes)
    kept = dots |> Enum.filter(&(&1.kind == :kept)) |> Enum.map(& &1.h) |> Enum.sort()

    %{
      index: i,
      monday: monday,
      label: Format.short(monday),
      total: figures.received,
      auto: figures.without_a_person,
      broken: figures.answered_late,
      suspended: 0,
      due: figures.answer_due,
      median: if(kept == [], do: nil, else: Enum.at(kept, div(length(kept), 2))),
      dots: dots
    }
  end

  # One dot for each quote of the week a person handled and answered: the hours to its price or
  # question. One not answered yet, late or not, has no time, so no dot.
  defp dots(monday, i, quotes) do
    for quote <- quotes,
        quote.route in [:estimator, :engineer],
        Date.beginning_of_week(Clock.date(quote.received_at), :monday) == monday,
        answered = first([quote.priced_at, quote.information_requested_at]),
        answered != nil do
      seconds = DateTime.diff(answered, quote.received_at)
      dx = (:erlang.phash2(quote.quote_id, 1000) / 1000 - 0.5) * 26

      %{
        dx: dx,
        x: 32 + i * 50 + 25 + dx,
        h: min(seconds / 3600, 7.9),
        kind: if(seconds > @four_hours, do: :broken, else: :kept)
      }
    end
  end

  defp first(times) do
    case Enum.reject(times, &is_nil/1) do
      [] -> nil
      given -> Enum.min(given, DateTime)
    end
  end

  defp totals(weeks, log_weeks, quotes) do
    sum = fn key -> log_weeks |> Enum.map(&Map.get(&1, key, 0)) |> Enum.sum() end

    received = weeks |> Enum.map(& &1.total) |> Enum.sum()
    auto = weeks |> Enum.map(& &1.auto) |> Enum.sum()
    broken = weeks |> Enum.map(& &1.broken) |> Enum.sum()
    suspended = weeks |> Enum.map(& &1.suspended) |> Enum.sum()
    due = weeks |> Enum.map(& &1.due) |> Enum.sum()
    accepted = sum.(:accepted)
    declined = sum.(:declined)
    lapsed = sum.(:lapsed)

    reasons =
      for {kind, label} <- @kinds do
        n =
          log_weeks
          |> Enum.map(&get_in(&1, [:referred_for, kind]))
          |> Enum.reject(&is_nil/1)
          |> Enum.sum()

        {label, n}
      end

    %{
      received: received,
      auto: auto,
      broken: broken,
      suspended: suspended,
      due: due,
      kept: received - broken - suspended - due,
      to_estimator: sum.(:through_estimator),
      to_engineer: sum.(:through_engineer),
      accepted: accepted,
      declined: declined,
      lapsed: lapsed,
      reasons: reasons,
      funnel: [
        {"Received", received},
        {"Priced", Enum.count(quotes, &(&1.priced_at != nil))},
        {"Sent", sum.(:sent)},
        {"Accepted", accepted},
        {"Handed over", Enum.count(quotes, &(&1.status == :handed_over))}
      ]
    }
  end

  defp charts(d) do
    weeks = Enum.map(d.weeks, &geometry/1)
    full = Enum.drop(weeks, -1)
    first = hd(full)
    last = List.last(full)
    person = d.received - d.auto
    answered = d.accepted + d.declined + d.lapsed

    Map.merge(d, %{
      weeks: weeks,
      hero: percent(d.kept, d.received - d.suspended - d.due),
      tiles: [
        Map.merge(
          %{
            label: "Priced automatically",
            value: percent(d.auto, d.received),
            note: "#{last.share} last week"
          },
          spark(full)
        ),
        %{
          label: "Win rate",
          value: percent(d.accepted, answered),
          note: "#{d.accepted} of #{answered} answered"
        },
        %{
          label: "Answered in 14 days",
          value: percent(d.accepted + d.declined, answered),
          note: "#{d.accepted + d.declined} of #{answered} · #{d.lapsed} lapsed"
        }
      ],
      share_caption:
        "Automatic: #{first.share} in the week of #{first.label}, #{last.share} last week",
      person: person,
      grid_a: for(v <- [0, 10, 20, 30], do: %{y: y_a(v) + 0.5, top: y_a(v) - 7, label: "#{v}"}),
      grid_b: for(h <- [0, 2, 4, 6, 8], do: %{y: y_b(h) + 0.5, top: y_b(h) - 7, label: "#{h} h"}),
      last_label_y: y_a(List.last(weeks).total) - 8,
      reason_bars: bars(d.reasons),
      funnel_bars: bars(d.funnel, d.received)
    })
  end

  defp geometry(week) do
    person = week.total - week.auto
    bar_x = 32 + week.index * 50 + 13
    auto_h = week.auto * (228 / 35)
    auto_y = 236 - auto_h
    person_h = person * (228 / 35)
    person_y = auto_y - 2 - person_h

    Map.merge(week, %{
      person: person,
      share: if(week.total > 0, do: "#{round(week.auto / week.total * 100)}%", else: "–"),
      median_label: if(week.median, do: hours_minutes(week.median), else: "–"),
      band_x: 32 + week.index * 50,
      cx: 32 + week.index * 50 + 25,
      bar_x: bar_x,
      auto_y: auto_y,
      auto_h: auto_h,
      person_path: top_rounded(bar_x, person_y, 24, person_h),
      med_y: week.median && y_b(week.median),
      dots:
        Enum.map(
          week.dots,
          &%{x: Float.round(&1.x * 1.0, 1), y: Float.round(y_b(&1.h), 1), kind: &1.kind}
        ),
      tip_left: min(420, max(18, 18 + (32 + week.index * 50 + 25) - 100))
    })
  end

  # A share of nothing is no figure: "–", as a week's share and median are.
  defp percent(_part, 0), do: "–"
  defp percent(part, whole), do: "#{round(part / whole * 100)}%"

  defp y_a(v), do: 236 - v * (228 / 35)
  defp y_b(h), do: 236 - h * (228 / 8)

  defp hours_minutes(h) do
    minutes = round(h * 60)
    "#{div(minutes, 60)} h #{String.pad_leading(Integer.to_string(rem(minutes, 60)), 2, "0")} m"
  end

  # A column whose top corners are rounded, 4 px at most.
  defp top_rounded(_x, _y, _w, h) when h <= 0, do: ""

  defp top_rounded(x, y, w, h) do
    r = min(4, h)

    "M#{n(x)},#{n(y + h)} V#{n(y + r)} Q#{n(x)},#{n(y)} #{n(x + r)},#{n(y)} H#{n(x + w - r)} " <>
      "Q#{n(x + w)},#{n(y)} #{n(x + w)},#{n(y + r)} V#{n(y + h)} Z"
  end

  defp n(v), do: v |> Kernel.*(1.0) |> Float.round(2) |> to_string()

  # The weekly share priced automatically, from none to all: a point for each week with
  # inquiries, so a week without any is a gap, and no line at all when none had any.
  defp spark(weeks) do
    step = 60 / max(length(weeks) - 1, 1)
    points = for w <- weeks, w.total > 0, do: {2 + w.index * step, 20 - w.auto / w.total * 18}
    spark_points(points)
  end

  defp spark_points([]), do: %{}

  defp spark_points(points) do
    {last_x, last_y} = List.last(points)

    %{
      points:
        Enum.map_join(points, " ", fn {x, y} ->
          "#{Float.round(x * 1.0, 1)},#{Float.round(y * 1.0, 1)}"
        end),
      last_x: last_x,
      last_y: last_y
    }
  end

  # Each row's bar against `of`, or the longest row; never against nothing, as none received is.
  defp bars(rows, of \\ nil) do
    top = max(of || rows |> Enum.map(&elem(&1, 1)) |> Enum.max(fn -> 1 end), 1)

    rows
    |> Enum.with_index()
    |> Enum.map(fn {{label, n}, i} -> %{label: label, n: n, i: i, pct: n / top * 100} end)
  end
end
