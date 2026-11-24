defmodule KestrowSalesWeb.Pipeline do
  @moduledoc """
  The pipeline as the Sales design draws it, from the quotes `KestrowSales.Quoting.pipeline/2`
  answers: seven columns that follow the process's stages, a card for each quote, and the one
  line of promises above them. Pure, so a page's board is that of the rows it is given at the
  time it is given.

  - **The four-hour promise** runs from `received_at`, and is kept by the first price or the
    first question to the customer (`priced_at`, `information_requested_at`).
  - **The fourteen-day promise** runs from `sent_at`, kept by an answer, and falls due when the
    quote lapses, 14 days to the hour after it was sent (it is valid through the day before,
    `valid_until`).
  - A card's clock is the share of its promise used: tertiary, ink in its last quarter or when it
    is the next due, accent once kept, error ink once broken.
  """

  alias KestrowSales.Clock
  alias KestrowSalesWeb.{Catalogue, Format}

  @four_hours 240
  @reader_gives_up 15
  @columns [
    received: "Received",
    read: "Prefilled",
    in_review: "In review",
    priced: "Priced",
    sent: "Sent",
    accepted: "Accepted",
    handed_over: "Handed over"
  ]
  @routes [all: "All", auto: "Auto", estimator: "Estimator", engineer: "Engineer"]
  @short %{"width_mm" => "Width", "height_mm" => "Height"}

  @doc "The route filter `param` names, `:all` for anything else."
  @spec route(String.t() | nil) :: :all | :auto | :estimator | :engineer
  def route("auto"), do: :auto
  def route("estimator"), do: :estimator
  def route("engineer"), do: :engineer
  def route(_all), do: :all

  @doc "The route filter's buttons, with how many cards each would show."
  @spec routes([struct()], DateTime.t()) :: [map()]
  def routes(quotes, now) do
    cards = cards(quotes, now)

    for {key, label} <- @routes do
      %{key: key, label: label, count: Enum.count(cards, &(key == :all or &1.route == key))}
    end
  end

  @doc """
  The seven columns, each with its cards on `route`, in reading order; `moved` names the quotes
  that changed column since the board was last drawn, and `stages` field service's stage of each
  order handed over, by quote id, as far as it was read.
  """
  @spec columns([struct()], DateTime.t(), atom(), MapSet.t(), map()) :: [map()]
  def columns(quotes, now, route, moved \\ MapSet.new(), stages \\ %{}) do
    cards = cards(quotes, now, stages)
    next = next_due(quotes, now)

    {columns, _i} =
      Enum.map_reduce(@columns, 0, fn {status, label}, i ->
        items =
          cards
          |> Enum.filter(&(&1.status == status and (route == :all or &1.route == route)))
          |> Enum.with_index(i)
          |> Enum.map(fn {card, n} ->
            %{card | i: n, moved?: MapSet.member?(moved, card.id)} |> ink(next)
          end)

        {%{status: status, label: label, items: items}, i + length(items)}
      end)

    columns
  end

  @doc """
  The quotes that reached their stage in the `seconds` before `now`, read from when each reached
  it: so a board drawn afresh, on coming back to it, washes a card that has just moved, as one
  that saw the move between two reads does. A quote just received has not moved: it rises.
  """
  @spec moved_lately([struct()], DateTime.t(), pos_integer()) :: MapSet.t()
  def moved_lately(quotes, now, seconds \\ 10) do
    for quote <- quotes,
        at = reached(quote),
        at != nil and DateTime.diff(now, at, :millisecond) in 0..(seconds * 1_000),
        into: MapSet.new(),
        do: quote.quote_id
  end

  defp reached(%{status: status, read_at: at}) when status in [:read, :in_review], do: at
  defp reached(%{status: :priced, priced_at: at}), do: at
  defp reached(%{status: :sent, sent_at: at}), do: at
  defp reached(%{status: status, answered_at: at}) when status in [:accepted, :declined], do: at
  defp reached(%{status: :handed_over, handed_over_at: at}), do: at
  defp reached(_received), do: nil

  @doc "How many quotes the board shows, whatever the filter."
  @spec count([struct()], DateTime.t()) :: non_neg_integer()
  def count(quotes, now), do: length(cards(quotes, now))

  @doc "The value of the quotes priced or sent, in pence."
  @spec open_value([struct()]) :: non_neg_integer()
  def open_value(quotes) do
    for %{status: status, total: total} <- quotes,
        status in [:priced, :sent],
        is_integer(total),
        reduce: 0,
        do: (sum -> sum + total)
  end

  @doc """
  The promise line: the four-hour promises running, the next due and the broken; the quotes
  awaiting an answer and the next due.
  """
  @spec promises([struct()], DateTime.t()) :: map()
  def promises(quotes, now) do
    open = Enum.filter(quotes, &(&1.status in [:received, :read, :in_review] and not kept?(&1)))
    {broken, running} = Enum.split_with(open, &(DateTime.compare(now, due(&1)) == :gt))

    awaiting =
      quotes
      |> Enum.filter(&(&1.status == :sent and &1.sent_at != nil))
      |> Enum.sort_by(&{DateTime.to_unix(answer_due(&1)), &1.reference})

    %{
      running: length(running),
      next: running |> Enum.sort_by(&due/1, DateTime) |> List.first() |> next_four_hour(),
      broken: broken |> Enum.sort_by(& &1.reference) |> Enum.map(& &1.reference),
      awaiting: length(awaiting),
      next_answer: awaiting |> List.first() |> next_answer()
    }
  end

  defp next_four_hour(nil), do: nil
  defp next_four_hour(quote), do: %{at: Format.time(due(quote)), ref: quote.reference}

  defp next_answer(nil), do: nil

  defp next_answer(quote) do
    date = Clock.date(answer_due(quote))

    %{
      at: "#{Enum.at(~w(Mon Tue Wed Thu Fri Sat Sun), Date.day_of_week(date) - 1)} #{date.day}",
      ref: quote.reference
    }
  end

  # The quote whose promise falls due first, of each kind: its card's clock is in ink.
  defp next_due(quotes, now) do
    four =
      quotes
      |> Enum.filter(&(&1.status in [:received, :read, :in_review] and not kept?(&1)))
      |> Enum.reject(&(DateTime.compare(now, due(&1)) == :gt))
      |> Enum.min_by(&due/1, DateTime, fn -> nil end)

    fourteen =
      quotes
      |> Enum.filter(&(&1.status == :sent and &1.sent_at != nil))
      |> Enum.min_by(&answer_due/1, DateTime, fn -> nil end)

    MapSet.new(for %{quote_id: id} <- [four, fourteen], do: id)
  end

  defp ink(%{clock: %{cls: ""} = clock} = card, next) do
    if MapSet.member?(next, card.id), do: %{card | clock: %{clock | cls: "is-ink"}}, else: card
  end

  defp ink(card, _next), do: card

  defp cards(quotes, now, stages \\ %{}) do
    quotes
    |> Enum.filter(&shown?(&1, now))
    |> Enum.sort_by(&order/1)
    |> Enum.map(&card(&1, now, stages))
  end

  # Declined and lapsed quotes leave the board; a handed-over one stays for 14 days.
  defp shown?(%{status: status}, _now) when status in [:declined, :expired], do: false

  defp shown?(%{status: :handed_over, answered_at: %DateTime{} = at}, now),
    do: DateTime.diff(now, at, :day) <= 14

  defp shown?(_quote, _now), do: true

  # Quotes waiting for an answer by when it is due; the rest by reference, the newest first.
  defp order(%{status: :sent, sent_at: %DateTime{} = sent, reference: ref}),
    do: {0, DateTime.to_unix(sent), ref}

  defp order(%{reference: ref}), do: {1, 0, invert(ref)}

  defp invert(ref), do: ref |> String.to_charlist() |> Enum.map(&(-&1))

  defp card(quote, now, stages) do
    %{
      id: quote.quote_id,
      status: quote.status,
      ref: quote.reference,
      cust: quote.customer_name,
      title:
        Enum.join(Enum.reject([quote.customer_name, place(quote)], &(&1 in [nil, ""])), ", "),
      route: if(quote.status in [:received, :read], do: nil, else: quote.route),
      line: line(quote, now),
      meta: meta(quote),
      clock: clock(quote, now, stages),
      i: 0,
      moved?: false
    }
  end

  defp place(%{site_address: address, postcode: postcode}) when is_binary(address) do
    town = address |> String.split(",") |> List.last() |> String.trim()
    Enum.join(Enum.reject([town, postcode], &is_nil/1), " ")
  end

  defp place(%{site_hint: hint, postcode: postcode}),
    do: Enum.join(Enum.reject([hint, postcode], &is_nil/1), " ")

  # One line: the amount once priced, the reason while in review.
  defp line(%{status: status, total: total}, _now)
       when status in [:priced, :sent, :accepted, :handed_over] and is_integer(total),
       do: {:value, Format.money(total)}

  defp line(%{status: :in_review} = quote, now), do: {:note, review_note(quote, now)}

  # The reading comes within seconds; an inquiry still unread after them waits for a person.
  defp line(%{status: :received, lines: [], received_at: at}, now) when is_struct(at, DateTime) do
    if DateTime.diff(now, at) > @reader_gives_up, do: {:note, "Reader down, fill by hand"}
  end

  defp line(_quote, _now), do: nil

  defp review_note(%{information_requested_at: %DateTime{} = at}, now),
    do: "Customer asked " <> Format.when_(at, now)

  defp review_note(%{lines: lines}, _now) do
    reasons =
      for line <- lines,
          line.progress in [:with_estimator, :with_engineer],
          reason <- line.evaluation.reasons,
          do: {line, reason}

    note(reasons)
  end

  defp note(reasons) do
    incompatible = Enum.find(reasons, fn {_line, reason} -> reason.kind == :incompatible end)
    non_standard = Enum.find(reasons, fn {_line, reason} -> reason.kind == :non_standard end)

    cond do
      incompatible -> incompatible_note(incompatible)
      non_standard && length(reasons) == 1 -> non_standard_note(non_standard)
      length(reasons) == 1 -> "1 reason to settle"
      true -> "#{length(reasons)} reasons to settle"
    end
  end

  defp incompatible_note({line, reason}) do
    case Catalogue.reason_attribute(reason) do
      "glazing" ->
        "Standard glass in #{setting(line, "fire_rating") || "a fire door"}"

      attribute ->
        "#{@short[attribute] || Catalogue.attribute(attribute)[:label] || attribute} #{setting(line, attribute)}, not made"
    end
  end

  defp non_standard_note({line, %{attribute: attribute}}),
    do: "#{@short[attribute] || attribute} #{setting(line, attribute)}, non-standard"

  defp setting(line, attribute) do
    Enum.find_value(line.evaluation.configuration, &(&1.attribute == attribute && &1.value)) ||
      Enum.find_value(line.fields, &(&1.attribute == attribute && &1.value))
  end

  defp meta(%{status: :handed_over, order_reference: ref}) when is_binary(ref), do: ref
  defp meta(%{lines: []} = quote), do: channel(quote.channel)

  defp meta(%{lines: lines}) do
    case Enum.find_value(lines, &unsure_quantity/1) do
      nil -> doorsets(Enum.sum(Enum.map(lines, &quantity/1)))
      words -> words
    end
  end

  defp channel(:whatsapp), do: "WhatsApp"
  defp channel(_email), do: "Email"

  defp doorsets(1), do: "1 doorset"
  defp doorsets(n), do: "#{n} doorsets"

  # A quantity the reader was unsure of is shown in the customer's words: "about 10".
  defp unsure_quantity(%{fields: fields}) do
    Enum.find_value(fields, fn
      %{attribute: "quantity", given_by: :read, confidence: c, source: source}
      when c < 70 and is_binary(source) ->
        source

      _field ->
        nil
    end)
  end

  defp quantity(%{evaluation: %{quantity: q}}) when is_integer(q), do: q

  defp quantity(%{fields: fields}) do
    Enum.find_value(fields, 0, fn
      %{attribute: "quantity", value: value} when is_binary(value) ->
        case Integer.parse(value) do
          {n, _rest} -> n
          :error -> nil
        end

      _field ->
        nil
    end)
  end

  defp clock(%{status: status} = quote, now, _stages)
       when status in [:received, :read, :in_review],
       do: four_hour(quote, now)

  defp clock(%{status: :priced} = quote, _now, _stages) do
    minutes = div(DateTime.diff(quote.priced_at || quote.received_at, quote.received_at), 60)

    cond do
      minutes > @four_hours -> broken(minutes - @four_hours)
      quote.route == :auto -> kept("at once")
      true -> kept("kept")
    end
  end

  defp clock(%{status: :sent} = quote, now, _stages), do: fourteen_day(quote, now)
  defp clock(%{status: :accepted}, _now, _stages), do: kept("handing over")

  defp clock(%{status: :handed_over, quote_id: id}, _now, stages),
    do: kept(Map.get(stages, id, "Handed over"))

  defp clock(_quote, _now, _stages), do: kept("kept")

  defp four_hour(quote, now) do
    elapsed = div(DateTime.diff(now, quote.received_at), 60)

    cond do
      kept?(quote) ->
        kept("kept")

      elapsed > @four_hours ->
        broken(elapsed - @four_hours)

      true ->
        running(elapsed, Format.hours_minutes(@four_hours - elapsed) <> " left", @four_hours)
    end
  end

  defp fourteen_day(%{sent_at: %DateTime{} = sent} = quote, now) do
    today = Clock.date(now)
    used = Date.diff(today, Clock.date(sent))
    left = Date.diff(Clock.date(answer_due(quote)), today)

    label =
      case left do
        n when n <= 0 -> "due today"
        1 -> "due tomorrow"
        n -> "in #{n} days"
      end

    running(used, label, 14)
  end

  defp fourteen_day(_quote, _now), do: kept("sent")

  defp running(used, label, of) do
    %{
      label: label,
      pct: min(100, used / of * 100),
      cls: if(used >= of * 3 / 4, do: "is-ink", else: ""),
      text_cls: ""
    }
  end

  defp kept(label), do: %{label: label, pct: 100, cls: "is-ok", text_cls: ""}

  defp broken(late_minutes) do
    label =
      if late_minutes >= 60,
        do: "#{div(late_minutes, 60)} h late",
        else: "#{max(late_minutes, 1)} m late"

    %{label: label, pct: 100, cls: "is-broken", text_cls: "is-broken"}
  end

  defp kept?(quote), do: quote.priced_at != nil or quote.information_requested_at != nil
  defp due(quote), do: DateTime.add(quote.received_at, @four_hours * 60)
  defp answer_due(quote), do: DateTime.add(quote.sent_at, 14, :day)
end
