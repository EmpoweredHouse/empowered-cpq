defmodule KestrowSales.InquiryReaderLLM.Answer do
  @moduledoc """
  Holds what Claude answered to the catalogue and to the reading `KestrowSales.InquiryReader`
  promises, whatever it answered: a line of a family the catalogue lacks is left out, and so is a
  field it does not name; each field of a line's family is there, in the catalogue's order; a
  value that is no option of its attribute, or no whole number of at least 0, is empty, with
  confidence 0, as is every empty value and a number too long to be a code; a confidence is held
  between 0 and 100. A source the inquiry does not hold is found in it again with its spaces,
  case and quotes made loose, or else left empty, so the words a page lights are the customer's
  own. Text the event cannot hold is empty; so is a date that is not one or is outside the years
  1 to 9999, and a window that ends before it starts.

  An answer with no line of the catalogue is no reading, `{:error, :no_line}`: the reader's
  promise is at least one line.
  """

  alias KestrowSales.{Catalog, InquiryReader}

  @doc """
  The reading in `answer`, Claude's JSON decoded, of the inquiry `text`; `{:error, :no_line}`
  when it gives no line of a family the catalogue has.
  """
  @spec reading(term(), String.t()) :: {:ok, InquiryReader.reading()} | {:error, :no_line}
  def reading(%{"lines" => lines} = answer, text) when is_list(lines) do
    {from, to} = window(date(answer["requested_from"]), date(answer["requested_to"]))

    reading = %{
      lines: Enum.flat_map(lines, &line(&1, text)),
      site_hint: words(answer["site"]),
      needed_by: date(answer["needed_by"]),
      requested_from: from,
      requested_to: to,
      contact_name: words(answer["contact_name"]),
      contact_role: words(answer["contact_role"])
    }

    if reading.lines == [], do: {:error, :no_line}, else: {:ok, reading}
  end

  def reading(_answer, _text), do: {:error, :no_line}

  defp line(%{"family" => id, "fields" => fields}, text) when is_binary(id) and is_map(fields),
    do: line(Catalog.family(id), fields, text)

  defp line(_line, _text), do: []

  defp line(nil, _fields, _text), do: []

  defp line(family, fields, text) do
    attributes = Map.new(family.attributes, &{&1.id, &1})

    [
      %{
        family: family.id,
        fields:
          for id <- Catalog.fields(family.id) do
            field(id, Map.get(attributes, id), Map.get(fields, id), text)
          end
      }
    ]
  end

  defp field(id, attribute, %{} = given, text) do
    value = value(attribute, given["value"])

    %{
      attribute: id,
      value: value,
      confidence: confidence(value, given["confidence"]),
      source: source(given["source"], text)
    }
  end

  defp field(id, _attribute, _given, _text),
    do: %{attribute: id, value: nil, confidence: 0, source: nil}

  # The quantity, and an attribute without options, is a whole number, written as a code: one
  # word of at most 64 characters, which a minus sign does not begin. A value the event would
  # refuse would leave the inquiry unread for good.
  defp value(%{options: options}, value) when is_list(options),
    do: if(Enum.any?(options, &(&1.id == value)), do: value)

  defp value(_number, value) when is_integer(value) and value >= 0,
    do: value |> Integer.to_string() |> code()

  defp value(_attribute, _value), do: nil

  defp code(text), do: if(KestrowSales.Values.Code.one_word(text), do: text)

  defp confidence(nil, _given), do: 0
  defp confidence(_value, given) when is_number(given), do: given |> round() |> max(0) |> min(100)
  defp confidence(_value, _given), do: 0

  defp source(words, text) when is_binary(words) do
    words = String.trim(words)

    cond do
      words == "" -> nil
      String.contains?(text, words) -> words
      true -> loosely(words, text)
    end
  end

  defp source(_words, _text), do: nil

  # The words in the text, with any run of spaces between them, in any case, and with a straight
  # or curly quote, or any dash, where the source has one: the span the text holds.
  defp loosely(words, text) do
    pattern =
      words
      |> String.split()
      |> Enum.map_join("\\s+", fn word ->
        word |> String.graphemes() |> Enum.map_join(&loose/1)
      end)

    with {:ok, regex} <- Regex.compile(pattern, "iu"),
         [found] <- Regex.run(regex, text),
         do: found,
         else: (_none -> nil)
  end

  defp loose(quote) when quote in ["'", "’", "‘"], do: "['’‘]"
  defp loose(quote) when quote in ["\"", "“", "”"], do: "[\"“”]"
  defp loose(dash) when dash in ["-", "–", "—"], do: "[-–—]"
  defp loose(grapheme), do: Regex.escape(grapheme)

  # Text the event's `:string` takes: no NUL, which the log cannot hold.
  defp words(words) when is_binary(words) do
    words = String.trim(words)
    if words != "" and EhosContract.Codec.text?(words), do: words
  end

  defp words(_words), do: nil

  # A day the event's `:date` takes: in the years 1 to 9999.
  defp date(iso) when is_binary(iso) do
    case Date.from_iso8601(iso) do
      {:ok, %Date{year: year} = date} when year in 1..9999 -> date
      _not_one -> nil
    end
  end

  defp date(_iso), do: nil

  defp window(%Date{} = from, %Date{} = to) do
    if Date.compare(from, to) == :gt, do: {nil, nil}, else: {from, to}
  end

  defp window(from, to), do: {from, to}
end
