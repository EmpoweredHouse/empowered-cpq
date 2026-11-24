defmodule KestrowSales.InquiryReader do
  @moduledoc """
  Reads an inquiry, in the customer's own words, into the fields of its lines: the domain's
  external `inquiry_reader`, which the quote's effect `read_inquiry` calls. It fills a form, and
  nothing more: for each field the value it read, how sure it is, and the words it read it from,
  and an empty value for what the customer did not write. It never prices or judges a line; the
  catalogue's rules do (`KestrowSales.Catalog.Rules`).

  Each line names a product family of the catalogue, and each field is the family's quantity or
  one of its attributes (`KestrowSales.Catalog.fields/1`), with a value as the catalogue writes
  it: an option's id, or a whole number.
  """

  @typedoc "One field: its value, or `nil` when the inquiry does not say it."
  @type field :: %{
          attribute: String.t(),
          value: String.t() | nil,
          confidence: 0..100,
          source: String.t() | nil
        }

  @typedoc "One product of the inquiry."
  @type line :: %{family: String.t(), fields: [field()]}

  @typedoc """
  What the reader read: at least one line, and, where the inquiry says them, the site, the day it
  is needed by, the window the installation is asked for, and who wrote it.
  """
  @type reading :: %{
          lines: [line(), ...],
          site_hint: String.t() | nil,
          needed_by: Date.t() | nil,
          requested_from: Date.t() | nil,
          requested_to: Date.t() | nil,
          contact_name: String.t() | nil,
          contact_role: String.t() | nil
        }

  @doc """
  Reads `text`, an inquiry received on `received_on`, which dates what the customer wrote
  relative to it ("by the end of January"). Answers at least one line, every field of its family
  present; `{:error, :unavailable}` when the reader cannot be reached, which waits for a retry.
  """
  @callback read(text :: String.t(), received_on :: Date.t()) ::
              {:ok, reading()} | {:error, :unavailable}

  @impl_module Application.compile_env!(:kestrow_sales, [__MODULE__, :impl])

  @doc "The implementation `config/*.exs` chose."
  @spec current() :: module()
  def current, do: @impl_module
end

defmodule KestrowSales.InquiryReaderImpl do
  @moduledoc """
  Reads a doorset inquiry by the phrases customers use ("12 FD60 double-leaf doorsets",
  "4no. FD 30 doors", "1800 wide", "some with glass", "non-glazed"), deterministically: the
  reader where no key for Claude is set or Claude gives no reading
  (`KestrowSales.InquiryReaderLLM`), and the seed's. A phrase that hedges ("about", "some") is read with low confidence. Whatever the
  text, it answers one doorset line, with empty fields for what it did not recognise. The window
  asked for is read from "between 11 and 29 January", "from 11 January to 29 January" or
  "1–12 February", the site from the place before a postcode district, and the
  contact from the name after a sign-off ("Thanks, Joanne Pryce", or the name on the next line).
  """

  @behaviour KestrowSales.InquiryReader

  alias KestrowSales.Catalog

  @family "doorset"

  @months ~w(january february march april may june july august september october november december)

  # The patterns built from parts, compiled once, when this module compiles.
  @needed_by Regex.compile!("\\bby the end of (#{Enum.join(@months, "|")})\\b", "i")

  # "between 11 and 29 January", "from 11 January to 29 January", or "1–12 February": a month
  # written with its capital, so "2 may need" is no window.
  @month "(" <> Enum.map_join(@months, "|", &String.capitalize/1) <> ")"
  @day "(\\d{1,2})(?:st|nd|rd|th)?"
  @start "#{@day}(?:\\s+#{@month})?(?:\\s+\\d{4})?"
  @finish "#{@day}\\s+#{@month}(?:\\s+(\\d{4}))?"
  @windows [
    Regex.compile!(
      "\\b(?:[Bb]etween|[Ff]rom)\\s+#{@start}\\s+(?:and|to|until|-|–)\\s+#{@finish}"
    ),
    Regex.compile!("\\b#{@start}\\s*(?:-|–)\\s*#{@finish}")
  ]

  # A sign-off is followed by a comma or a line break, or by the name alone at the end of its
  # line: "Thank you. We need…" names nobody. The role is the line under the name, up to a comma
  # ("Package Manager, Calder Vale Construction Ltd").
  @word "[A-Z][A-Za-z'’]*[a-z]"
  @name "#{@word}(?:[ -]#{@word})?"
  @sign_off "(?i:many thanks|thank you|thanks|kind regards|best regards|regards|best wishes|cheers)(?! (?i:in advance))"
  @after_sign_off ",\\s*|[!.]?[ \\t]*\\r?\\n\\s*|[ \\t]+(?=#{@name}[ \\t]*(?:\\r?\\n|$))"
  @role "(?:[ \\t]*\\r?\\n[ \\t]*(?!Sent from)([A-Z][A-Za-z&'’ -]{1,60}?)[ \\t]*(?:,|\\r?\\n|$))?"
  @contact Regex.compile!("\\b#{@sign_off}\\b(?:#{@after_sign_off})(#{@name})#{@role}")

  @impl true
  def read(text, received_on) do
    found =
      Map.new(
        [
          quantity(text),
          fire_rating(text),
          leaves(text),
          size(text, :width),
          size(text, :height),
          glazing(text),
          hardware(text)
        ]
        |> Enum.reject(&is_nil/1)
      )

    fields =
      for attribute <- Catalog.fields(@family) do
        Map.get(found, attribute, %{attribute: attribute, value: nil, confidence: 0, source: nil})
      end

    {requested_from, requested_to} = window(text, received_on)
    {contact_name, contact_role} = contact(text)

    {:ok,
     %{
       lines: [%{family: @family, fields: fields}],
       site_hint: site(text),
       needed_by: needed_by(text, received_on),
       requested_from: requested_from,
       requested_to: requested_to,
       contact_name: contact_name,
       contact_role: contact_role
     }}
  end

  # A count stands before the doors it counts, with "x" or "no." between them, "no" or "nr" on
  # the number, or nothing ("4no FD30", "4 no. FD30", "4 x FD60", "4 FD 30 doors", "16 new FD30
  # doors"); a "no" apart from the number is a word, and the 30 of "FD 30" is a rating.
  defp quantity(text) do
    doors = "(?:fd[\\s-]?\\d{2}|fire|doorsets?|doors?|single|double|internal)"

    first(
      [
        {~r/\babout\s+(\d{1,4})\b/i, &field("quantity", &1, 50, &2)},
        {~r/(?<!fd )(?<!fd-)\b(\d{1,4})(?:(?:no|nr)\.?|\s*(?:x|×|no\.|nr\.))?\s*(?:(?:new|replacement)\s+)?(?=#{doors})/i,
         &field("quantity", &1, 95, &2)},
        {~r/\b(?:an?|one)\s+(?=#{doors})/i, fixed("quantity", "1", 80)}
      ],
      text
    )
  end

  defp fire_rating(text) do
    first(
      [
        {~r/\bFD[\s-]?(30|60)\b/i, &field("fire_rating", "FD" <> &1, 95, &2)},
        {~r/\b(?:non[- ]fire|not fire[- ]rated)\b/i, fixed("fire_rating", "none", 85)},
        {~r/\bfire[- ](?:rated\s+)?doors?\b/i, fixed("fire_rating", nil, 0)}
      ],
      text
    )
  end

  defp leaves(text) do
    first(
      [
        {~r/\bdouble[- ]leaf\b|\bdouble door(?:set)?s?\b|\bpairs? of doors\b/i,
         fixed("leaves", "double", 95)},
        {~r/\bsingle[- ]leaf\b|\bsingle door(?:set)?s?\b/i, fixed("leaves", "single", 95)}
      ],
      text
    )
  end

  defp size(text, :width) do
    first(
      [
        {~r/\b(\d{3,4})\s*(?:mm\s*)?wide\b/i, &field("width_mm", &1, 90, &2)},
        {~r/\b(\d{3,4})\s*(?:mm\s*)?x\s*\d{3,4}/i, &field("width_mm", &1, 85, &2)},
        {~r/\bstandard size\b/i, fixed("width_mm", nil, 0)}
      ],
      text
    )
  end

  defp size(text, :height) do
    first(
      [
        {~r/\b(\d{3,4})\s*(?:mm\s*)?(?:high|tall)\b/i, &field("height_mm", &1, 90, &2)},
        {~r/\b\d{3,4}\s*(?:mm\s*)?x\s*(\d{3,4})/i, &field("height_mm", &1, 85, &2)}
      ],
      text
    )
  end

  # What says there is glass is looked for once what says there is none is taken out ("without
  # vision panels" says none): an inquiry that says both ("some glazed, some non-glazed") is read as
  # some with glass, uncertain, for a person to settle. "Solid" counts as no glass only where nothing says glass, since a solid door may still
  # have a panel ("solid core").
  defp glazing(text) do
    [{no_glass, _none}] = no_glass()

    case {first(no_glass(), text), first(glass(), Regex.replace(no_glass, text, " "))} do
      {nil, nil} -> first([{~r/\bsolid\b(?! core)/i, fixed("glazing", "none", 80)}], text)
      {none, nil} -> none
      {nil, glass} -> glass
      {_none, {"glazing", glass}} -> field("glazing", "vision_panel", 40, glass.source)
    end
  end

  defp no_glass do
    [
      {~r/\bnon[- ]?glazed\b|\bunglazed\b|\bno (?:glass|glazing|vision panels?)\b|\bwithout (?:glass|glazing|vision panels?)\b/i,
       fixed("glazing", "none", 90)}
    ]
  end

  defp glass do
    [
      {~r/\bfire[- ]rated (?:glass|vision panels?)\b|\bfire glass\b/i,
       fixed("glazing", "vision_panel_fire_rated", 90)},
      {~r/\b(?:plain|standard|clear) glass\b/i, fixed("glazing", "vision_panel_standard", 85)},
      {~r/\bsome (?:with glass|glazed)\b/i, fixed("glazing", "vision_panel", 40)},
      {~r/\bvision panels?\b|\bglazed\b|\bwith glass\b/i, fixed("glazing", "vision_panel", 90)}
    ]
  end

  defp hardware(text) do
    first(
      [
        {~r/\bpanic (?:bars?|hardware)\b|\bpush[- ]bars?\b/i, fixed("hardware", "panic_bar", 90)},
        {~r/\belectric locks?\b|\bmag ?locks?\b|\baccess control\b/i,
         fixed("hardware", "electric_lock", 85)},
        {~r/\blevers?(?: handles?)?\b/i, fixed("hardware", "lever", 90)}
      ],
      text
    )
  end

  # The site is the place a postcode district closes, on one line ("Kelham Island Lofts, Alma
  # Street, Sheffield S3"), a fire rating being no district; or the town after "site in" or before
  # "site".
  defp site(text) do
    Enum.find_value(
      [
        ~r/\b((?:[A-Z][\w'’-]*(?:[ ]+[A-Z][\w'’-]*)*,[ ]+)+[A-Z][a-z]+[ ]+(?!FD\d)[A-Z]{1,2}\d{1,2}[A-Z]?)\b/,
        ~r/\bsite in ([A-Z][A-Za-z-]+)/,
        ~r/\bat our ([A-Z][A-Za-z-]+) site\b/
      ],
      fn pattern -> with [_match, site] <- Regex.run(pattern, text), do: site end
    )
  end

  defp needed_by(text, received_on) do
    case Regex.run(@needed_by, text) do
      [_match, month] -> end_of_next(month, received_on)
      nil -> nil
    end
  end

  defp window(text, received_on),
    do: @windows |> Enum.find_value(&Regex.run(&1, text)) |> dated_window(received_on)

  defp dated_window([_match, from_day, from_month, to_day, to_month | year], received_on),
    do: dated_window(from_day, from_month, to_day, to_month, year, received_on)

  defp dated_window(nil, _received_on), do: {nil, nil}

  # The window's end is the first such day on or after `received_on`, or in the year written; its
  # start is the day named before it, in the month named, or else the latest month that puts it
  # before the end: "between 28 and 3 March" starts on 28 February.
  defp dated_window(from_day, from_month, to_day, to_month, year, received_on) do
    with {:ok, to} <- day_of(to_day, to_month, year, received_on),
         {:ok, from} <- start(String.to_integer(from_day), from_month, to) do
      {from, to}
    else
      _no_such_day -> {nil, nil}
    end
  end

  defp start(day, "", to) do
    month = if day > to.day, do: Date.shift(Date.beginning_of_month(to), month: -1), else: to
    Date.new(month.year, month.month, day)
  end

  # A start after its end was written for the year before: "from 28 December to 8 January".
  defp start(day, month, to) do
    with {:ok, from} <- Date.new(to.year, month_number(month), day) do
      if Date.compare(from, to) == :gt,
        do: Date.new(to.year - 1, from.month, day),
        else: {:ok, from}
    end
  end

  defp day_of(day, month, [year], _received_on),
    do: Date.new(String.to_integer(year), month_number(month), String.to_integer(day))

  defp day_of(day, month, [], received_on) do
    with {:ok, date} <-
           Date.new(received_on.year, month_number(month), String.to_integer(day)) do
      if Date.compare(date, received_on) == :lt,
        do: Date.new(date.year + 1, date.month, date.day),
        else: {:ok, date}
    end
  end

  defp month_number(month), do: Enum.find_index(@months, &(&1 == String.downcase(month))) + 1

  defp contact(text), do: @contact |> Regex.scan(text) |> List.last() |> signed()

  defp signed(nil), do: {nil, nil}
  defp signed([_match, name]), do: {name, nil}
  defp signed([_match, name, role]), do: {name, String.trim(role)}

  # The last day of the month named, the first time it ends on or after `received_on`.
  defp end_of_next(month, received_on) do
    number = month_number(month)
    this_year = Date.end_of_month(Date.new!(received_on.year, number, 1))

    if Date.compare(this_year, received_on) == :lt,
      do: Date.end_of_month(Date.new!(received_on.year + 1, number, 1)),
      else: this_year
  end

  defp first(patterns, text) do
    Enum.find_value(patterns, fn {pattern, build} ->
      with [source | captured] <- Regex.run(pattern, text),
           do: build.(List.first(captured), String.trim(source))
    end)
  end

  defp field(attribute, value, confidence, source),
    do: {attribute, %{attribute: attribute, value: value, confidence: confidence, source: source}}

  # A field whose value the phrase gives whole, as "panic bars" gives `panic_bar`.
  defp fixed(attribute, value, confidence),
    do: fn _captured, source -> field(attribute, value, confidence, source) end
end
