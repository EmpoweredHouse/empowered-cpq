defmodule KestrowSalesWeb.InquiryView do
  @moduledoc """
  What screen 2 of the Sales design shows of an inquiry: the fields the reader read, how sure it
  was, the words it read each from; the rules the catalogue checked, one line a rule; and the
  verdict. Pure, from the quote `KestrowSales.Quoting.quote_detail/2` answers.
  """

  alias KestrowSalesWeb.{Catalogue, Format, QuoteView}

  @labels [
    {"quantity", "Quantity"},
    {"fire_rating", "Fire rating"},
    {"leaves", "Leaves"},
    {"width_mm", "Width"},
    {"height_mm", "Height"},
    {"glazing", "Glazing"},
    {"hardware", "Hardware"}
  ]
  @glazing %{
    "none" => "No glass",
    "vision_panel" => "Vision panel",
    "vision_panel_standard" => "Standard vision panel",
    "vision_panel_fire_rated" => "Fire-rated vision panel"
  }
  @hardware %{
    "lever" => "Lever handles",
    "panic_bar" => "Panic bars",
    "electric_lock" => "Electric lock"
  }
  @mono ~w(quantity fire_rating width_mm height_mm)

  @check "M5 8.2l2 2 4-4.2"
  @plus "M8 5v6M5 8h6"
  @cross "M5.8 5.8l4.4 4.4M10.2 5.8l-4.4 4.4"
  @ok "stroke: var(--accent-mark)"
  @bad "stroke: var(--error-ink)"

  @doc """
  The rows of "Read by the assistant", in the catalogue's order, then the site and the dates
  wanted: each with its value as the design writes it and how sure the reader was, or absent.
  """
  @spec fields(struct() | nil) :: [map()]
  def fields(nil), do: Enum.map(@labels ++ [{"site", "Site"}, {"window", "Wanted"}], &waiting/1)

  def fields(quote) do
    line = List.first(quote.lines)
    read = (line && line.fields) || []

    attributes =
      for {attribute, label} <- @labels do
        case Enum.find(read, &(&1.attribute == attribute and &1.value != nil)) do
          nil ->
            %{
              key: attribute,
              label: label,
              value: nil,
              conf: nil,
              mono?: false,
              absent: "Not in the message"
            }

          field ->
            %{
              key: attribute,
              label: label,
              value: value(attribute, field.value),
              conf: field.confidence,
              mono?: attribute in @mono,
              absent: nil
            }
        end
      end

    attributes ++
      [
        %{
          key: "site",
          label: "Site",
          value: quote.site_hint,
          conf: nil,
          mono?: false,
          absent: "Not read"
        },
        %{
          key: "window",
          label: "Wanted",
          value: wanted(quote),
          conf: nil,
          mono?: true,
          absent: "Not read"
        }
      ]
  end

  defp waiting({key, label}),
    do: %{key: key, label: label, value: :waiting, conf: nil, mono?: false, absent: nil}

  defp value(attribute, value) when attribute in ~w(width_mm height_mm), do: "#{value} mm"
  defp value("leaves", "double"), do: "Double leaf"
  defp value("leaves", "single"), do: "Single leaf"
  defp value("fire_rating", "none"), do: "Not fire-rated"
  defp value("glazing", value), do: @glazing[value] || value
  defp value("hardware", value), do: @hardware[value] || value
  defp value(_attribute, value), do: value

  defp wanted(%{requested_from_hint: %Date{} = from, requested_to_hint: %Date{} = to}),
    do: Format.range_year(from, to)

  defp wanted(%{needed_by: %Date{} = by}), do: "by #{Format.date(by)}"
  defp wanted(_quote), do: nil

  @doc """
  "Checked by the rules": the confidence check, what is missing, each rule that applies, whether
  it passed, and the parts a rule added.
  """
  @spec rules(struct()) :: [map()]
  def rules(%{lines: []}), do: []

  def rules(quote) do
    line = List.first(quote.lines)
    evaluation = line.evaluation
    reasons = evaluation.reasons
    min = Catalogue.terms().min_confidence

    missing = for r <- reasons, r.kind == :missing, do: Catalogue.reason_attribute(r)
    uncertain = for r <- reasons, r.kind == :uncertain, do: Catalogue.reason_attribute(r)

    ([missing_rule(missing), confidence_rule(uncertain, missing, min)] ++
       applied(line, reasons))
    |> Enum.reject(&is_nil/1)
  end

  defp missing_rule([]), do: nil

  defp missing_rule(missing) do
    names = missing |> Enum.map(&label/1) |> join()
    verb = if length(missing) == 1, do: "is", else: "are"

    rule(
      "Missing",
      Enum.join(missing, ", "),
      "#{String.capitalize(names)} #{verb} not in the message",
      @cross,
      @bad
    )
  end

  defp confidence_rule([], [], min),
    do:
      rule(
        "Confidence",
        "min_confidence #{min}",
        "Every field read at #{min}% or more",
        @check,
        @ok
      )

  defp confidence_rule([], _missing, min),
    do:
      rule(
        "Confidence",
        "min_confidence #{min}",
        "What was read, read at #{min}% or more",
        @check,
        @ok
      )

  defp confidence_rule(uncertain, _missing, min) do
    names = uncertain |> Enum.map(&label/1) |> join()

    rule(
      "Confidence",
      "min_confidence #{min}",
      "#{String.capitalize(names)} read below #{min}%",
      @cross,
      @bad
    )
  end

  defp applied(line, reasons) do
    for rule <- Catalogue.rules(),
        applies?(rule, line),
        text = applied(rule, line, reasons),
        do: text
  end

  defp applied(%{type: :requires, adds: [_ | _] = adds} = rule, _line, _reasons) do
    text =
      if rule.id == "fire_rated_needs_seals_and_closer",
        do: "Seals and a certified closer on every fire-rated leaf",
        else: rule.label

    rule("Requires", rule.id, text, @plus, @ok)
    |> Map.put(:adds, "+ " <> Enum.map_join(adds, ", ", & &1.sku))
  end

  defp applied(%{type: :excludes} = rule, line, reasons) do
    fire = QuoteView.setting(line, "fire_rating")

    if Enum.any?(reasons, &(&1.rule == rule.id)),
      do:
        rule(
          "Excludes",
          rule.id,
          "Standard glass in an #{fire} doorset: not allowed",
          @cross,
          @bad
        ),
      else:
        rule("Excludes", rule.id, "Fire-rated glass in an #{fire} doorset: allowed", @check, @ok)
  end

  defp applied(%{type: :range} = rule, line, reasons) do
    value = QuoteView.setting(line, rule.attribute)
    reason = Enum.find(reasons, &(&1.rule == rule.id))
    what = if rule.attribute == "height_mm", do: "Height", else: "Width"
    family = for_what(rule, line)

    cond do
      is_nil(value) or default?(line, rule.attribute) ->
        nil

      is_nil(reason) ->
        rule("Range", rule.id, "#{what} #{value} mm: standard#{family}", @check, @ok)

      reason.kind == :non_standard ->
        rule("Range", rule.id, "#{what} #{value} mm: needs an engineer#{family}", @cross, @bad)

      true ->
        rule("Range", rule.id, "#{what} #{value} mm: not made#{family}", @cross, @bad)
    end
  end

  defp applied(%{type: :labour, minutes: minutes} = rule, line, _reasons)
       when is_integer(minutes) do
    what = rule |> for_what(line) |> String.replace_prefix(" for ", "")

    rule(
      "Labour",
      rule.id,
      "#{what}: #{minutes} minutes more to set out and fire-stop",
      @plus,
      @ok
    )
  end

  defp applied(%{type: :qualification, qualification: qualification} = rule, _line, _reasons)
       when is_binary(qualification) do
    rule(
      "Qualification",
      rule.id,
      "Needs a qualified #{String.replace(qualification, "_", " ")}",
      @check,
      @ok
    )
  end

  defp applied(_rule, _line, _reasons), do: nil

  # A value the catalogue filled in was not the customer's to check: the page shows what was read.
  defp default?(line, attribute),
    do:
      Enum.any?(
        line.evaluation.configuration,
        &(&1.attribute == attribute and &1.origin == :default)
      )

  defp for_what(%{when: conditions}, line) do
    fire = if Map.has_key?(conditions, "fire_rating"), do: QuoteView.setting(line, "fire_rating")

    leaves =
      if Map.has_key?(conditions, "leaves"), do: "#{QuoteView.setting(line, "leaves")} leaf"

    what = [fire, leaves] |> Enum.reject(&(&1 in [nil, "none"])) |> Enum.join(" ")
    if what == "", do: "", else: " for #{what}"
  end

  defp applies?(%{type: :requires, sets: sets, adds: []}, _line) when sets != %{}, do: false

  # A rule that excludes a combination is checked wherever the line has what it is about (the
  # glass of a fire door), and shown passed or refused.
  defp applies?(%{type: :excludes} = rule, line) do
    about = Catalogue.reason_attribute(%{attribute: nil, rule: rule.id})

    matches?(Map.delete(rule.when, about), line) and
      QuoteView.setting(line, about) not in [nil, "none"]
  end

  defp applies?(rule, line), do: matches?(rule.when, line)

  defp matches?(conditions, line),
    do:
      Enum.all?(conditions, fn {attribute, values} ->
        QuoteView.setting(line, attribute) in values
      end)

  defp rule(kind, id, text, icon, style),
    do: %{kind: kind, id: id, text: text, icon: icon, style: style, adds: nil}

  defp label("width_mm"), do: "width"
  defp label("height_mm"), do: "height"
  defp label(attribute), do: attribute |> String.replace("_", " ")

  defp join([one]), do: one
  defp join(list), do: Enum.join(Enum.drop(list, -1), ", ") <> " and " <> List.last(list)

  @doc """
  The verdict that closes the rules: priced without a person, with the price and what it is, or
  where the lines went and why.
  """
  @spec verdict(struct()) :: map() | nil
  def verdict(%{status: status}) when status in [:received, :read], do: nil

  def verdict(%{route: :auto, total: total} = quote) when is_integer(total) do
    price = QuoteView.price(quote)

    %{
      kind: :priced,
      title: "Priced without a person",
      price: Format.money(total),
      note: "#{price.doorsets} doorsets · #{price.crew_hours} crew hours"
    }
  end

  def verdict(quote) do
    reasons = for line <- quote.lines, r <- line.referred_with || line.evaluation.reasons, do: r
    to = if quote.route == :engineer, do: "an engineer", else: "an estimator"
    %{kind: :referred, title: "Goes to #{to}", price: nil, note: reasons_note(reasons)}
  end

  defp reasons_note(reasons) do
    by_kind = Enum.group_by(reasons, & &1.kind)

    parts =
      for {kind, word} <- [
            missing: "missing",
            uncertain: "uncertain",
            incompatible: "incompatible",
            non_standard: "non-standard"
          ],
          list = Map.get(by_kind, kind, []),
          list != [] do
        "#{list |> Enum.map(&label(Catalogue.reason_attribute(&1) || "line")) |> Enum.uniq() |> join()} #{word}"
      end

    n = length(reasons)
    "#{n} #{if n == 1, do: "reason", else: "reasons"}: #{Enum.join(parts, "; ")}"
  end
end
