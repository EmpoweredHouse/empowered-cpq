defmodule KestrowSalesWeb.DashboardHistory do
  @moduledoc """
  The dashboard's weeks before 23 November 2026, when the application began to record: a fixture
  of demonstration data, never imported into the log, and labelled on the page as such
  (docs/quoting.md, "Decisions"). The figures are the Sales design's: eleven weeks from
  7 September, and the twelve weeks' totals less the week the log holds.

  The dots of "Hours to a price or a question" are drawn from the design's own seeded random
  numbers (mulberry32, seed 147, and a Box-Muller normal), so the page draws the dots the design
  drew.
  """

  import Bitwise

  @first ~D[2026-09-07]
  @labels [
    "7 Sep",
    "14 Sep",
    "21 Sep",
    "28 Sep",
    "5 Oct",
    "12 Oct",
    "19 Oct",
    "26 Oct",
    "2 Nov",
    "9 Nov",
    "16 Nov"
  ]
  @total [24, 27, 25, 29, 26, 31, 28, 30, 27, 32, 25]
  @auto [11, 13, 12, 15, 14, 17, 16, 18, 17, 21, 17]
  @broken [0, 0, 2, 0, 0, 1, 0, 2, 0, 0, 1]
  @suspended [0, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0]
  @median_hours [2.1, 2.0, 2.2, 1.9, 1.8, 1.7, 1.6, 1.5, 1.4, 1.3, 1.2]

  @doc "The Monday the application's own log begins: the weeks before it are this fixture's."
  @spec log_begins() :: Date.t()
  def log_begins, do: Date.add(@first, 7 * length(@labels))

  @doc """
  The fixture's weeks, each with its Monday, its label, the inquiries received, those priced
  without a person, the four-hour promises broken and suspended, the hours each line a person
  handled took (`times`, sorted), and the dots of the broken and the suspended (`late`).
  """
  @spec weeks() :: [map()]
  def weeks do
    {weeks, _seed} =
      [@labels, @total, @auto, @broken, @suspended, @median_hours]
      |> Enum.zip()
      |> Enum.with_index()
      |> Enum.map_reduce(147, fn {{label, total, auto, broken, suspended, median}, i}, seed ->
        week(i, label, total, auto, broken, suspended, median, seed)
      end)

    weeks
  end

  defp week(i, label, total, auto, broken, suspended, median, seed) do
    kept = total - auto - broken - suspended

    {times, seed} =
      Enum.map_reduce(1..kept//1, seed, fn _k, seed ->
        {g, seed} = gauss(seed)
        {min(3.85, max(0.2, median * :math.exp(g * 0.5))), seed}
      end)

    times = Enum.sort(times)
    {kept_dots, seed} = Enum.map_reduce(times, seed, fn h, seed -> jitter(seed, 26, h, :kept) end)
    {broken_dots, seed} = late(broken, seed, 22, 4.3, 2.6, :broken)
    {suspended_dots, seed} = late(suspended, seed, 26, 4.4, 2.4, :suspended)

    {%{
       index: i,
       monday: Date.add(@first, 7 * i),
       label: label,
       total: total,
       auto: auto,
       broken: broken,
       suspended: suspended,
       median: if(times == [], do: nil, else: Enum.at(times, div(length(times), 2))),
       dots: kept_dots ++ broken_dots ++ suspended_dots
     }, seed}
  end

  defp late(n, seed, spread, from, span, kind) do
    Enum.map_reduce(1..n//1, seed, fn _k, seed ->
      {dx, seed} = next(seed)
      {r, seed} = next(seed)
      {%{dx: (dx - 0.5) * spread, h: from + r * span, kind: kind}, seed}
    end)
  end

  defp jitter(seed, spread, h, kind) do
    {dx, seed} = next(seed)
    {%{dx: (dx - 0.5) * spread, h: h, kind: kind}, seed}
  end

  @doc """
  The twelve weeks' totals the design shows, less the week the log holds, which the page adds:
  why a person was needed, where the inquiries went, and the customers' answers.
  """
  @spec totals() :: map()
  def totals do
    %{
      reasons: %{missing: 78, uncertain: 61, non_standard: 25, incompatible: 11},
      to_estimator: 109,
      to_engineer: 24,
      priced: 247,
      sent: 249,
      accepted: 117,
      declined: 113,
      lapsed: 16,
      handed_over: 116
    }
  end

  # mulberry32, as JavaScript computes it, on unsigned 32-bit integers.
  defp next(seed) do
    seed = band(seed + 0x6D2B79F5, 0xFFFFFFFF)
    t = imul(bxor(seed, seed >>> 15), bor(1, seed))
    t = bxor(band(t + imul(bxor(t, t >>> 7), bor(61, t)), 0xFFFFFFFF), t)
    {bxor(t, t >>> 14) / 4_294_967_296, seed}
  end

  defp imul(a, b), do: band(a * b, 0xFFFFFFFF)

  # A standard normal, by Box-Muller, as the design draws it.
  defp gauss(seed) do
    {u, seed} = nonzero(seed)
    {v, seed} = nonzero(seed)
    {:math.sqrt(-2 * :math.log(u)) * :math.cos(2 * :math.pi() * v), seed}
  end

  defp nonzero(seed) do
    case next(seed) do
      {+0.0, seed} -> nonzero(seed)
      {r, seed} -> {r, seed}
    end
  end
end
