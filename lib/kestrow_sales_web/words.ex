defmodule KestrowSalesWeb.Words do
  @moduledoc """
  The customer's words, cut where the inquiry reader read a field from them: each field's
  `source` is found in the text, and the text becomes segments, plain or a source with the
  fields it fed (one span can feed two, "1800 x 2100": the width and the height).
  """

  @typedoc "A run of the text, and the fields read from it, none for plain text."
  @type segment :: %{text: String.t(), fields: [String.t()], unsure?: boolean()}

  @doc """
  The segments of `text`, from `fields` (each with `attribute`, `source` and `confidence`): a
  source below `min_confidence` is unsure. A source the text does not hold is left out.
  """
  @spec segments(String.t(), [map()], integer()) :: [segment()]
  def segments(text, fields, min_confidence) do
    spans =
      fields
      |> Enum.filter(
        &(is_binary(&1.source) and &1.source != "" and &1.given_by == :read and &1.value != nil)
      )
      |> Enum.group_by(& &1.source)
      |> Enum.flat_map(fn {source, fed} -> span(text, source, fed, min_confidence) end)
      |> Enum.sort_by(& &1.at)
      |> without_overlaps()

    cut(text, spans, 0, [])
  end

  defp span(text, source, fed, min_confidence) do
    case :binary.match(text, source) do
      {at, length} ->
        [
          %{
            at: at,
            length: length,
            fields: Enum.map(fed, & &1.attribute),
            unsure?: Enum.any?(fed, &(&1.confidence < min_confidence))
          }
        ]

      :nomatch ->
        []
    end
  end

  defp without_overlaps(spans) do
    {kept, _end} =
      Enum.reduce(spans, {[], 0}, fn span, {kept, until} ->
        if span.at >= until, do: {[span | kept], span.at + span.length}, else: {kept, until}
      end)

    Enum.reverse(kept)
  end

  defp cut(text, [], from, acc),
    do: Enum.reverse(plain(binary_part(text, from, byte_size(text) - from), acc))

  defp cut(text, [span | rest], from, acc) do
    acc = plain(binary_part(text, from, span.at - from), acc)

    segment = %{
      text: binary_part(text, span.at, span.length),
      fields: span.fields,
      unsure?: span.unsure?
    }

    cut(text, rest, span.at + span.length, [segment | acc])
  end

  defp plain("", acc), do: acc
  defp plain(text, acc), do: [%{text: text, fields: [], unsure?: false} | acc]
end
