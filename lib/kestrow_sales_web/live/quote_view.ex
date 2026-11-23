defmodule KestrowSalesWeb.QuoteView do
  @moduledoc """
  What the quote's screens show of a quote, as the Sales design writes it: its header, its
  stages, its line as a title and a spec, the components with the parts a rule added, the price's
  parts, the site and the dates, field service's estimate inside the dates wanted, and the
  promise pills. Pure, from the row `KestrowSales.Quoting.quote_detail/2` answers.
  """

  alias KestrowSalesWeb.{Catalogue, Format}

  @four_hours 240
  @glazing %{
    "none" => "no glass",
    "vision_panel" => "vision panel",
    "vision_panel_standard" => "standard vision panel",
    "vision_panel_fire_rated" => "fire-rated vision panel"
  }
  @hardware %{
    "lever" => "lever handles",
    "panic_bar" => "panic bars",
    "electric_lock" => "electric lock"
  }
  # The order the design lists a doorset's parts in: frame, leaves, cores, hinges, bolts, glass,
  # hardware; then what the rules added.
  @part_order ~w(DS-FRAME DS-LEAF DS-CORE DS-HINGE DS-FLUSH DS-VP DS-HW)

  @doc "`Email from Joanne Pryce, 08:31`: how and when the inquiry came, against `now`."
  @spec from(struct(), DateTime.t()) :: String.t()
  def from(quote, now) do
    channel = if quote.channel == :whatsapp, do: "WhatsApp", else: "Email"
    who = if quote.contact_name, do: " from #{quote.contact_name}", else: ""
    "#{channel}#{who}, #{Format.when_(quote.received_at, now, with_time: true)}"
  end

  @doc "The site as one line: `Kirkgate Student Residence, Leeds LS2`, or what the inquiry said."
  @spec site(struct()) :: String.t()
  def site(%{site_address: address, postcode: postcode}) when is_binary(address),
    do: Enum.join(Enum.reject([address, postcode], &is_nil/1), " ")

  def site(%{site_hint: hint}) when is_binary(hint), do: hint
  def site(_quote), do: "Site not given"

  @doc "Whether the site and the dates are confirmed."
  @spec site_confirmed?(struct()) :: boolean()
  def site_confirmed?(quote), do: quote.postcode != nil and quote.requested_from != nil

  @doc "`11–29 Jan 2027`: the dates the customer asked for."
  @spec wanted(struct()) :: String.t()
  def wanted(%{requested_from: %Date{} = from, requested_to: %Date{} = to}),
    do: Format.range_year(from, to)

  def wanted(_quote), do: ""

  @doc "The value of a quote's setting `attribute` on `line`, else what was read."
  @spec setting(map(), String.t()) :: String.t() | nil
  def setting(line, attribute) do
    Enum.find_value(line.evaluation.configuration, &(&1.attribute == attribute && &1.value)) ||
      Enum.find_value(line.fields, &(&1.attribute == attribute && &1.value))
  end

  @doc "A line's quantity."
  @spec quantity(map()) :: non_neg_integer()
  def quantity(%{evaluation: %{quantity: q}}) when is_integer(q), do: q

  def quantity(line) do
    case Integer.parse(setting(line, "quantity") || "") do
      {n, _rest} -> n
      :error -> 0
    end
  end

  @doc "`12 × FD60 double-leaf doorset`."
  @spec line_title(map()) :: String.t()
  def line_title(line) do
    fire = setting(line, "fire_rating")
    fire = if fire in [nil, "none"], do: "", else: fire <> " "
    leaves = if setting(line, "leaves") == "double", do: "double-leaf", else: "single-leaf"
    "#{quantity(line)} × #{fire}#{leaves} doorset"
  end

  @doc "`1800 × 2100 mm`."
  @spec size(map()) :: String.t()
  def size(line), do: "#{setting(line, "width_mm")} × #{setting(line, "height_mm")} mm"

  @doc "`fire-rated vision panel · panic bars`."
  @spec spec(map()) :: String.t()
  def spec(line) do
    Enum.join(
      [@glazing[setting(line, "glazing")], @hardware[setting(line, "hardware")]]
      |> Enum.reject(&is_nil/1),
      " · "
    )
  end

  @doc "The line as the customer's quote describes it: the glass, the hardware, what fire doors bring."
  @spec description(map()) :: String.t()
  def description(line) do
    glazing = @glazing[setting(line, "glazing")] || ""
    hardware = @hardware[setting(line, "hardware")] || ""
    first = String.capitalize(glazing) <> if(hardware != "", do: ", #{hardware}", else: "")

    if setting(line, "fire_rating") in ["FD30", "FD60"] do
      first <>
        ", intumescent seals and smoke brushes, certified overhead closers. " <>
        "Supplied and installed by qualified fire door installers."
    else
      first <> ". Supplied and installed by our own installers."
    end
  end

  @doc "The route badge of a quote: its label, class and what it means."
  @spec route(atom() | nil) :: {String.t(), String.t(), String.t()}
  def route(:engineer),
    do: {"Engineer", "", "Approved by an engineer, then priced by the rules"}

  def route(:estimator),
    do: {"Estimator", "", "Settled by an estimator, then priced by the rules"}

  def route(_auto), do: {"Auto", "badge-success", "Priced by the rules, no reason for a person"}

  @doc """
  The components of `line`, each with its quantity for the whole line and its amount, the parts a
  rule added last, tinted, with the rule.
  """
  @spec components(map()) :: [map()]
  def components(line) do
    q = quantity(line)

    line.evaluation.components
    |> Enum.sort_by(&{&1.rule != nil, rank(&1.sku)})
    |> Enum.map(fn need ->
      %{
        sku: need.sku,
        label: Catalogue.component(need.sku),
        qty: need.quantity * q,
        amount: Format.money(need.unit_price * need.quantity * q),
        rule: need.rule,
        rule_title: rule_title(need.rule)
      }
    end)
  end

  defp rank(sku), do: Enum.find_index(@part_order, &String.starts_with?(sku, &1)) || 99

  defp rule_title(nil), do: nil

  defp rule_title(rule) do
    case Catalogue.rule(rule) do
      %{label: label} -> "Added by #{rule}: #{lower_first(label)}"
      nil -> "Added by #{rule}"
    end
  end

  defp lower_first(<<first::utf8, rest::binary>>), do: String.downcase(<<first::utf8>>) <> rest

  @doc """
  The price's parts over every line: components, labour (with its hours at the labour rate), the
  margin and the total; the price of one doorset when the quote has one line.
  """
  @spec price(struct()) :: map()
  def price(quote) do
    evaluations = Enum.map(quote.lines, & &1.evaluation)
    labour = sum(evaluations, :labour_cost)
    rate = Catalogue.terms().labour_pence_per_hour

    %{
      unit: unit(evaluations),
      components: Format.money(sum(evaluations, :component_cost)),
      labour: Format.money(labour),
      hours: hours(labour, rate),
      rate: Format.money(rate),
      margin_percent: Catalogue.terms().margin_percent,
      margin: Format.money(sum(evaluations, :margin)),
      total: Format.money(quote.total || sum(evaluations, :line_price)),
      crew_hours: sum(evaluations, :crew_hours),
      doorsets: Enum.sum(Enum.map(quote.lines, &quantity/1))
    }
  end

  defp unit([%{unit_price: unit}]) when is_integer(unit), do: Format.money(unit)
  defp unit(_lines), do: nil

  defp sum(evaluations, key), do: evaluations |> Enum.map(&(Map.get(&1, key) || 0)) |> Enum.sum()

  # Hours as the labour rate charges them: whole when they are, else to two places.
  defp hours(labour, rate) when rem(labour, rate) == 0, do: Integer.to_string(div(labour, rate))

  defp hours(labour, rate) do
    (labour / rate)
    |> Float.round(2)
    |> :erlang.float_to_binary(decimals: 2)
    |> String.trim_trailing("0")
  end

  @doc """
  The stages from received to handed over, each `is-done`, `is-current`, `is-skipped` or not
  reached, with the times the quote holds.
  """
  @spec stages(struct(), DateTime.t()) :: map()
  def stages(quote, now) do
    current =
      case quote.status do
        :handed_over -> 6
        status when status in [:accepted, :declined] -> 5
        status when status in [:sent, :expired] -> 4
        _priced -> 3
      end

    cls = &stage_class(&1, current)

    %{
      received: Format.when_(quote.received_at, now),
      read: read(quote, now),
      review: review(quote.route),
      priced: priced(quote, now),
      priced_cls: cls.(3),
      sent_cls: cls.(4),
      answer: if(quote.status == :declined, do: "Declined", else: "Accepted"),
      answer_cls: cls.(5),
      handed_cls: cls.(6),
      lines: Enum.map([3, 4, 5], &if(current > &1, do: "is-done", else: ""))
    }
  end

  defp read(%{read_by: :estimator}, _now), do: "by hand"
  defp read(%{read_at: %DateTime{} = at}, now), do: Format.when_(at, now)
  defp read(quote, now), do: Format.when_(quote.received_at, now)

  defp stage_class(i, current) when i < current, do: "is-done"
  defp stage_class(current, current), do: "is-current"
  defp stage_class(_i, _current), do: ""

  defp review(:engineer), do: {"is-done", "with an engineer"}
  defp review(:estimator), do: {"is-done", "with an estimator"}
  defp review(_auto), do: {"is-skipped", "not needed"}

  defp priced(%{priced_at: nil}, _now), do: ""

  defp priced(quote, now) do
    minutes = div(DateTime.diff(quote.priced_at, quote.received_at), 60)
    at = Format.when_(quote.priced_at, now)

    if minutes > @four_hours, do: "#{at}, #{div(minutes - @four_hours, 60)} h late", else: at
  end

  @doc """
  Field service's estimate inside the dates wanted: the window as a heading, what limited it,
  and the two bars, in per cent of the span both cover.
  """
  @spec estimate(struct()) :: map() | nil
  def estimate(%{earliest_start: nil}), do: nil

  def estimate(quote) do
    s = quote.earliest_start
    e = quote.estimated_end
    w0 = quote.requested_from || s
    w1 = quote.requested_to || e
    lo = Enum.min([day(w0), day(s)])
    hi = Enum.max([day(w1) + 1, day(e) + 1])
    pct = fn d -> Float.round((d - lo) / (hi - lo) * 100, 1) end

    %{
      range: Format.long_range(s, e),
      by: limited_by(quote),
      installers: quote.qualified_installers,
      wanted: Format.range(w0, w1),
      short: Format.range(s, e),
      wanted_left: pct.(day(w0)),
      wanted_width: Float.round(pct.(day(w1) + 1) - pct.(day(w0)), 1),
      est_left: pct.(day(s)),
      est_width: max(1.5, Float.round(pct.(day(e) + 1) - pct.(day(s)), 1)),
      from: Format.date(s)
    }
  end

  defp day(date), do: Date.to_gregorian_days(date)

  # Field service starts on the day asked for when nothing holds it back: the design says so.
  defp limited_by(%{earliest_start: s, requested_from: s}), do: "the wanted start"
  defp limited_by(%{limited_by: :crew}), do: "crew"
  defp limited_by(_parts), do: "parts"

  @doc "What field service will be asked: `Fire door installer · 96 crew hours · parts in 21 days · from 11 Jan`."
  @spec ask_line(map()) :: String.t()
  def ask_line(request) do
    who =
      case request.required_qualifications do
        [] -> "Installer"
        list -> list |> Enum.map_join(" and ", &humanize/1) |> String.capitalize()
      end

    "#{who} · #{request.install_hours} crew hours · parts in #{request.parts_lead_days} days · from #{Format.short(request.requested_from)}"
  end

  defp humanize(code), do: String.replace(code, "_", " ")

  @doc """
  The four-hour promise as a detail page's pill: due when, how much is used, kept or broken.
  """
  @spec four_hour_pill(struct(), DateTime.t()) :: map()
  def four_hour_pill(quote, now) do
    due = DateTime.add(quote.received_at, @four_hours * 60)

    kept_at =
      Enum.min(
        [quote.priced_at, quote.information_requested_at] |> Enum.reject(&is_nil/1),
        DateTime,
        fn -> nil end
      )

    elapsed = div(DateTime.diff(now, quote.received_at), 60)
    due_label = Format.when_(due, now, with_time: true)

    cond do
      kept_at && DateTime.compare(kept_at, due) != :gt ->
        how = if kept_at == quote.information_requested_at, do: "asked", else: "priced"

        pill(
          due_label,
          "kept, #{how} #{Format.when_(kept_at, now, with_time: true)}",
          "k-mono k-accent",
          100,
          "is-ok"
        )

      kept_at || elapsed > @four_hours ->
        late = div(DateTime.diff(kept_at || now, due), 60)
        pill(due_label, late_label(late), "k-mono k-error", 100, "is-broken")

      true ->
        left = @four_hours - elapsed

        pill(
          due_label,
          Format.hours_minutes(left) <> " left",
          "k-mono k-ink",
          max(2, elapsed / @four_hours * 100),
          "is-ink"
        )
    end
  end

  defp late_label(minutes) when minutes >= 60, do: "#{div(minutes, 60)} h late"
  defp late_label(minutes), do: "#{max(minutes, 1)} m late"

  defp pill(due, text, text_cls, pct, meter),
    do: %{due: due, text: text, text_cls: text_cls, pct: pct, meter: meter}

  @doc """
  The fourteen-day promise as a pill: due when the quote lapses, the days left, kept by an answer.
  """
  @spec fourteen_day_pill(struct(), DateTime.t()) :: map() | nil
  def fourteen_day_pill(%{sent_at: nil}, _now), do: nil

  def fourteen_day_pill(quote, now) do
    today = DateTime.to_date(now)
    used = Date.diff(today, DateTime.to_date(quote.sent_at))
    # Due when the quote lapses: 14 days to the hour after it was sent.
    lapses = quote.sent_at |> DateTime.add(14, :day) |> DateTime.to_date()
    due = Format.day(lapses)

    if quote.answered_at do
      day = Date.diff(DateTime.to_date(quote.answered_at), DateTime.to_date(quote.sent_at)) + 1
      pill(due, "kept, answered day #{day}", "k-mono k-accent", 100, "is-ok")
    else
      left = Date.diff(lapses, today)
      text = if left == 1, do: "1 day left", else: "#{max(left, 0)} days left"
      ink = used >= 11

      pill(
        due,
        text,
        if(ink, do: "k-mono k-ink", else: "k-mono k-ink-2"),
        max(2, round(used / 14 * 100)),
        if(ink, do: "is-ink", else: "")
      )
    end
  end
end
