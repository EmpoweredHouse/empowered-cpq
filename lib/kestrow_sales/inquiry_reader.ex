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

  @typedoc "What the reader read: at least one line, and where and when, if the inquiry says."
  @type reading :: %{lines: [line(), ...], site_hint: String.t() | nil, needed_by: Date.t() | nil}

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
  "1800 wide", "some with glass"), deterministically, until the language model's adapter
  replaces it. A phrase that hedges ("about", "some") is read with low confidence. Whatever the
  text, it answers one doorset line, with empty fields for what it did not recognise.
  """

  @behaviour KestrowSales.InquiryReader

  alias KestrowSales.Catalog

  @family "doorset"

  @months ~w(january february march april may june july august september october november december)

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

    {:ok,
     %{
       lines: [%{family: @family, fields: fields}],
       site_hint: site(text),
       needed_by: needed_by(text, received_on)
     }}
  end

  defp quantity(text) do
    first(
      [
        {~r/\babout\s+(\d{1,4})\b/i, &field("quantity", &1, 50, &2)},
        {~r/\b(\d{1,4})\s+(?=(?:x\s+)?(?:fd\d{2}|fire|doorsets?|doors?|single|double|internal))/i,
         &field("quantity", &1, 95, &2)},
        {~r/\b(?:an?|one)\s+(?=(?:fd\d{2}|fire|single|double|doorset|door|internal))/i,
         fixed("quantity", "1", 80)}
      ],
      text
    )
  end

  defp fire_rating(text) do
    first(
      [
        {~r/\bFD\s?(30|60)\b/i, &field("fire_rating", "FD" <> &1, 95, &2)},
        {~r/\b(?:non[- ]fire|not fire[- ]rated)\b/i, fixed("fire_rating", "none", 85)},
        {~r/\bfire[- ](?:rated\s+)?doors?\b/i, fixed("fire_rating", nil, 0)}
      ],
      text
    )
  end

  defp leaves(text) do
    first(
      [
        {~r/\bdouble[- ]leaf\b|\bdouble doors?\b|\bpairs? of doors\b/i,
         fixed("leaves", "double", 95)},
        {~r/\bsingle[- ]leaf\b|\bsingle doors?\b/i, fixed("leaves", "single", 95)}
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

  defp glazing(text) do
    first(
      [
        {~r/\bfire[- ]rated glass\b|\bfire glass\b/i,
         fixed("glazing", "vision_panel_fire_rated", 90)},
        {~r/\b(?:plain|standard|clear) glass\b/i, fixed("glazing", "vision_panel_standard", 85)},
        {~r/\bsome (?:with glass|glazed)\b/i, fixed("glazing", "vision_panel", 40)},
        {~r/\bvision panels?\b|\bglazed\b|\bwith glass\b/i, fixed("glazing", "vision_panel", 90)},
        {~r/\bno glass\b|\bunglazed\b|\bsolid\b/i, fixed("glazing", "none", 90)}
      ],
      text
    )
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

  defp site(text) do
    Enum.find_value([~r/\bsite in ([A-Z][A-Za-z-]+)/, ~r/\bat our ([A-Z][A-Za-z-]+) site\b/], fn
      pattern -> with [_match, town] <- Regex.run(pattern, text), do: town
    end)
  end

  defp needed_by(text, received_on) do
    case Regex.run(~r/\bby the end of (#{Enum.join(@months, "|")})\b/i, text) do
      [_match, month] -> end_of_next(month, received_on)
      nil -> nil
    end
  end

  # The last day of the month named, the first time it ends on or after `received_on`.
  defp end_of_next(month, received_on) do
    number = Enum.find_index(@months, &(&1 == String.downcase(month))) + 1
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
