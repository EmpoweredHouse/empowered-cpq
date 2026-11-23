defmodule KestrowSalesWeb.Format do
  @moduledoc """
  How the pages write money, dates and times, as the Sales design's build notes set them:
  money from pence, en-GB grouping, always two decimals (`£30,750.72`); dates `Mon 18 Jan 2027`,
  ranges `11–29 Jan 2027`; times on a 24-hour clock (`10:21`). Times are shown in UTC, which is
  London's time from the end of October to the end of March.
  """

  @days ~w(Mon Tue Wed Thu Fri Sat Sun)
  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

  @doc "Pence as pounds: `3_075_072` is `£30,750.72`; `nil` is an empty string."
  @spec money(integer() | nil) :: String.t()
  def money(nil), do: ""

  def money(pence) when is_integer(pence) do
    pounds = div(pence, 100)
    rest = rem(pence, 100)
    "£" <> group(pounds) <> "." <> String.pad_leading(Integer.to_string(rest), 2, "0")
  end

  defp group(n) do
    n
    |> Integer.to_string()
    |> String.reverse()
    |> String.graphemes()
    |> Enum.chunk_every(3)
    |> Enum.map_join(",", &Enum.join/1)
    |> String.reverse()
  end

  @doc "A whole number with en-GB grouping: `1240` is `1,240`."
  @spec number(integer()) :: String.t()
  def number(n), do: group(n)

  @doc "The time of day, `08:31`."
  @spec time(DateTime.t() | nil) :: String.t()
  def time(nil), do: ""
  def time(%DateTime{} = at), do: Calendar.strftime(at, "%H:%M")

  @doc "`Wed 25 Nov`: the top bar's day."
  @spec day(Date.t() | DateTime.t()) :: String.t()
  def day(%DateTime{} = at), do: day(DateTime.to_date(at))
  def day(%Date{} = date), do: "#{weekday(date)} #{date.day} #{month(date)}"

  @doc "`Mon 18 Jan 2027`."
  @spec date(Date.t() | nil) :: String.t()
  def date(nil), do: ""
  def date(%Date{} = date), do: "#{day(date)} #{date.year}"

  @doc "`24 Nov`: a day without its weekday."
  @spec short(Date.t() | DateTime.t()) :: String.t()
  def short(%DateTime{} = at), do: short(DateTime.to_date(at))
  def short(%Date{} = date), do: "#{date.day} #{month(date)}"

  @doc """
  A time today as `08:31`, another day's as `24 Nov`, and with `:with_time` as `24 Nov 15:10`,
  against `now`.
  """
  @spec when_(DateTime.t() | nil, DateTime.t(), keyword()) :: String.t()
  def when_(at, now, opts \\ [])
  def when_(nil, _now, _opts), do: ""

  def when_(%DateTime{} = at, %DateTime{} = now, opts) do
    cond do
      DateTime.to_date(at) == DateTime.to_date(now) -> time(at)
      opts[:with_time] -> short(at) <> " " <> time(at)
      true -> short(at)
    end
  end

  @doc "`11–29 Jan`, `30 Nov–4 Dec`, or `18 Jan` for one day."
  @spec range(Date.t(), Date.t()) :: String.t()
  def range(%Date{} = a, %Date{} = a), do: short(a)

  def range(%Date{} = a, %Date{} = b) do
    if a.month == b.month and a.year == b.year,
      do: "#{a.day}–#{b.day} #{month(b)}",
      else: "#{short(a)}–#{short(b)}"
  end

  @doc "`11–29 Jan 2027`: a range with its year."
  @spec range_year(Date.t(), Date.t()) :: String.t()
  def range_year(%Date{} = a, %Date{} = b), do: "#{range(a, b)} #{b.year}"

  @doc "`Mon 18 – Mon 25 Jan 2027`, `Mon 30 Nov – Fri 4 Dec 2026`, or one long date."
  @spec long_range(Date.t(), Date.t()) :: String.t()
  def long_range(%Date{} = a, %Date{} = a), do: date(a)

  def long_range(%Date{} = a, %Date{} = b) do
    if a.month == b.month and a.year == b.year,
      do: "#{weekday(a)} #{a.day} – #{date(b)}",
      else: "#{day(a)} – #{date(b)}"
  end

  @doc "`11/01/2027`: a date as a form shows it."
  @spec dmy(Date.t() | nil) :: String.t()
  def dmy(nil), do: ""

  def dmy(%Date{} = date) do
    Enum.map_join([date.day, date.month], "/", &String.pad_leading(Integer.to_string(&1), 2, "0")) <>
      "/#{date.year}"
  end

  @doc "A date a form sent as `dd/mm/yyyy` or ISO 8601, or `nil` for anything else."
  @spec parse_date(String.t() | nil) :: Date.t() | nil
  def parse_date(nil), do: nil

  def parse_date(text) when is_binary(text) do
    text = String.trim(text)

    with [d, m, y] <- String.split(text, "/"),
         {day, ""} <- Integer.parse(d),
         {month, ""} <- Integer.parse(m),
         {year, ""} <- Integer.parse(y),
         {:ok, date} <- Date.new(year, month, day) do
      date
    else
      _not_dmy -> iso(text)
    end
  end

  defp iso(text) do
    case Date.from_iso8601(text) do
      {:ok, date} -> date
      _not_a_date -> nil
    end
  end

  @doc "Minutes as `2 h 10 m`, `0 h 05 m`."
  @spec hours_minutes(integer()) :: String.t()
  def hours_minutes(minutes) do
    "#{div(minutes, 60)} h #{String.pad_leading(Integer.to_string(rem(minutes, 60)), 2, "0")} m"
  end

  @doc "A person's initials: `Ruth Ellison` is `RE`."
  @spec initials(String.t()) :: String.t()
  def initials(name) do
    name
    |> String.split(~r/\s+/, trim: true)
    |> Enum.take(2)
    |> Enum.map_join(&String.first/1)
    |> String.upcase()
  end

  defp weekday(date), do: Enum.at(@days, Date.day_of_week(date) - 1)
  defp month(date), do: Enum.at(@months, date.month - 1)
end
