defmodule KestrowSalesWeb.EngineerComponents do
  @moduledoc """
  Screen 5 of the Sales design, the engineer's review of a non-standard line: the reason as the
  title, the rule's bands with the value asked, what else passes, the customer's words, and the
  decision, with the price if approved. Anyone but an engineer sees it read-only.

  The decision is the line's own, as the quote keeps it (`decision`, `decided_by`, `decided_at`,
  `decision_note`), the engineer named by `KestrowSales.People`. `KestrowSalesWeb.QuoteLive`
  hands this module its events, and holds a refusal under `:decision`.
  """
  use KestrowSalesWeb, :html

  import KestrowSalesWeb.QuoteComponents, only: [crumbs: 1, promise_pill: 1]

  alias KestrowSales.Quoting
  alias KestrowSalesWeb.{Catalogue, Format, Icons, QuoteView, Refusal, SignedIn, Words}

  @width 800

  @doc false
  def handle_event("decide", %{"decision" => %{"note" => note}, "outcome" => outcome}, socket) do
    quote = socket.assigns.quote
    line = line(quote)
    params = %{"line_id" => line.line_id, "note" => note}

    call =
      if outcome == "approve",
        do: &Quoting.approve_line/3,
        else: &Quoting.reject_line/3

    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, _receipt} <- call.(actor, socket.assigns.quote_id, params) do
      {:noreply, socket |> KestrowSalesWeb.QuoteLive.reread() |> assign(:decision, nil)}
    else
      {:error, reason} ->
        {:noreply, assign(socket, :decision, %{error: Refusal.message(reason), note: note})}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # The line referred to an engineer, or the one approved or rejected on this page.
  defp line(quote) do
    Enum.find(quote.lines, &(&1.progress == :with_engineer)) ||
      Enum.find(
        quote.lines,
        &((&1.referred_with || []) |> Enum.any?(fn r -> r.kind == :non_standard end))
      ) ||
      List.first(quote.lines)
  end

  @doc "The screen."
  attr :quote, :map, required: true
  attr :now, DateTime, required: true
  attr :person, :map, required: true
  attr :decision, :map, default: nil, doc: "a refusal of the decision sent, with its note"
  attr :names, :map, default: %{}, doc: "people's names by id, to name the engineer"

  def engineer_screen(assigns) do
    quote = assigns.quote
    line = line(quote)
    reason = reason(line)
    rule = Catalogue.rule(reason && reason.rule)
    value = number(QuoteView.setting(line, reason && reason.attribute))
    decision = outcome(line)

    assigns =
      assign(assigns,
        line: line,
        reason: reason,
        rule: rule,
        value: value,
        band: band(rule, value),
        outcome: decision,
        passes: passes(line, reason),
        segments: Words.segments(quote.raw_text, line.fields, Catalogue.terms().min_confidence),
        pill: QuoteView.four_hour_pill(quote, assigns.now),
        engineer?: assigns.person.engineer?,
        price: line.evaluation.line_price,
        doorsets: QuoteView.quantity(line),
        crew_hours: line.evaluation.crew_hours,
        note: (assigns.decision && assigns.decision[:note]) || "",
        record: recorded(line, assigns.names)
      )

    ~H"""
    <main
      class="k-page"
      id="engineer"
      style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 16px 32px 20px"
    >
      <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
        <div style="display: flex; flex-direction: column; gap: 4px; min-width: 0">
          <.crumbs quote={@quote} />
          <h1 class="k-title">{@quote.customer_name}</h1>
          <p class="eh-caption" style="display: flex; align-items: center; gap: 8px">
            <span class="badge" id="status-badge">{status(@outcome)}</span>
            <span class="k-ref">{@quote.reference}</span><span>·</span>
            <span>{QuoteView.site(@quote)}</span><span>·</span>
            <span>Referred by the rules, {Format.when_(@quote.received_at, @now)}</span>
          </p>
        </div>
        <.promise_pill id="four-hour-promise" label="4-hour promise" pill={@pill} />
      </div>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: minmax(0, 1fr) 400px; align-items: start; gap: 16px">
        <section
          class="k-card"
          style="display: flex; flex-direction: column; gap: 20px; padding: 22px 24px 24px"
          aria-label="Why it needs an engineer"
          id="why"
        >
          <h2
            class="k-h2"
            title={"Non-standard · #{@reason && @reason.attribute} · rule #{@reason && @reason.rule}"}
          >
            {title(@line, @reason, @value)}
          </h2>

          <figure :if={@band} style="display: flex; flex-direction: column; gap: 6px; margin: 4px 0 0">
            <div style="position: relative; height: 22px; width: 800px">
              <span class="eh-eyebrow" style="position: absolute; left: 0; bottom: 0; font-size: 10px">
                Standard
              </span>
              <span
                class="eh-eyebrow"
                style={"position: absolute; left: #{@band.std_x + 4}px; bottom: 0; font-size: 10px"}
              >
                Needs an engineer
              </span>
              <span
                class="eh-eyebrow"
                style={"position: absolute; left: #{@band.eng_x + 4}px; bottom: 0; font-size: 10px"}
              >
                Not made
              </span>
            </div>
            <svg
              width="800"
              height="92"
              viewBox="0 0 800 92"
              role="img"
              aria-label={@band.label}
            >
              <defs>
                <pattern
                  id="eng-hatch"
                  width="6"
                  height="6"
                  patternUnits="userSpaceOnUse"
                  patternTransform="rotate(45)"
                >
                  <line
                    x1="0"
                    y1="0"
                    x2="0"
                    y2="6"
                    style="stroke: var(--border-strong); stroke-width: 1.5"
                  >
                  </line>
                </pattern>
              </defs>
              <rect
                class="k-grow"
                x="0"
                y="20"
                width={@band.std_x - 2}
                height="40"
                rx="4"
                style="fill: var(--surface-3); stroke: var(--border-soft); --i: 0; transform-box: fill-box"
              >
              </rect>
              <rect
                class="k-grow"
                x={@band.std_x}
                y="20"
                width={@band.eng_x - @band.std_x - 2}
                height="40"
                style="fill: url(#eng-hatch); stroke: var(--border-strong); --i: 2; transform-box: fill-box"
              >
              </rect>
              <rect
                class="k-grow"
                x={@band.eng_x}
                y="20"
                width={800 - @band.eng_x}
                height="40"
                rx="4"
                style="fill: var(--error-soft); stroke: var(--error-border); --i: 4; transform-box: fill-box"
              >
              </rect>
              <g class="k-drop" style="--i: 7">
                <line
                  x1={@band.x}
                  y1="8"
                  x2={@band.x}
                  y2="72"
                  style="stroke: var(--accent-mark); stroke-width: 2"
                >
                </line>
                <circle
                  cx={@band.x}
                  cy="40"
                  r="6"
                  style="fill: var(--accent-mark); stroke: var(--surface-1); stroke-width: 2"
                >
                </circle>
              </g>
              <g style="stroke: var(--border-strong)">
                <line :for={t <- @band.ticks} x1={t.line_x} y1="64" x2={t.line_x} y2="70"></line>
              </g>
            </svg>
            <div
              class="k-mono"
              style="position: relative; height: 16px; width: 800px; font-size: 11px; color: var(--text-tertiary)"
            >
              <span :for={t <- @band.ticks} style={t.style}>{t.label}</span>
            </div>
            <p
              class="k-drop"
              style="--i: 8; display: flex; align-items: center; gap: 8px; margin-top: 4px; font-size: 13px; color: var(--text-primary)"
            >
              <span style="width: 10px; height: 10px; border-radius: 50%; background: var(--accent-mark)"></span>
              <span class="k-mono">{@value} mm</span>
              <span class="k-ink-2">asked, {@band.margin}</span>
            </p>
          </figure>

          <div class="k-line"></div>

          <div style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 24px">
            <div style="display: flex; flex-direction: column; gap: 10px">
              <h3 class="k-h3" style="font-size: 13px">Everything else passes</h3>
              <ul style="display: flex; flex-direction: column; gap: 8px" id="passes">
                <li
                  :for={{text, title} <- @passes}
                  style="display: grid; grid-template-columns: 16px 1fr; gap: 10px; align-items: start; font-size: 13px; color: var(--text-primary)"
                  title={title}
                >
                  <Icons.tick style="stroke: var(--accent-mark); margin-top: 2px" /><span>{text}</span>
                </li>
              </ul>
            </div>
            <div style="display: flex; flex-direction: column; gap: 10px">
              <h3 class="k-h3" style="font-size: 13px">The customer's words</h3>
              <%!-- The text keeps its own line breaks: no whitespace of the template may enter it. --%>
              <p
                class="k-well"
                style="padding: 12px 14px; font-size: 13px; line-height: 1.6; color: var(--text-primary); white-space: pre-wrap"
                phx-no-format
              ><span :for={s <- @segments} class={@reason && @reason.attribute in s.fields && "k-src is-read"}>{s.text}</span></p>
            </div>
          </div>
        </section>

        <section
          class="k-card"
          style="display: flex; flex-direction: column; gap: 14px; padding: 20px 22px"
          aria-label="Your decision"
          id="decision"
        >
          <%= case @outcome do %>
            <% :approved -> %>
              <div
                class="k-rise"
                style="display: flex; flex-direction: column; gap: 10px"
                id="approved"
              >
                <span style="width: 40px; height: 40px; border-radius: 50%; display: grid; place-items: center; background: var(--accent-soft); border: 1px solid var(--accent-border)">
                  <svg
                    width="20"
                    height="20"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke-width="1.8"
                    aria-hidden="true"
                    style="stroke: var(--accent-ink)"
                  >
                    <path d="M5 12.5l4.5 4.5L19 7.5"></path>
                  </svg>
                </span>
                <h2 class="k-h2">Line approved</h2>
                <p :if={@record} class="eh-caption" style="font-size: 12px">
                  {@record.by}, <span class="k-mono">{Format.when_(@record.at, @now)}</span>
                </p>
                <p
                  :if={@record && @record.note != ""}
                  class="k-well"
                  style="padding: 10px 12px; font-size: 13px; color: var(--text-secondary)"
                >
                  {@record.note}
                </p>
                <.link
                  :if={@quote.status != :in_review}
                  id="open-quote"
                  class="btn btn-primary k-rise"
                  navigate={~p"/quotes/#{@quote.quote_id}"}
                  style="align-self: flex-start"
                >
                  Open quote<Icons.arrow />
                </.link>
              </div>
            <% :rejected -> %>
              <div
                class="k-rise"
                style="display: flex; flex-direction: column; gap: 10px"
                id="rejected"
              >
                <span style="width: 40px; height: 40px; border-radius: 50%; display: grid; place-items: center; background: var(--surface-2); border: 1px solid var(--border-soft)">
                  <svg
                    width="20"
                    height="20"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    stroke-width="1.6"
                    aria-hidden="true"
                  >
                    <path d="M9 14l-5-5 5-5"></path><path d="M4 9h10a6 6 0 0 1 0 12h-3"></path>
                  </svg>
                </span>
                <h2 class="k-h2">Back to the estimator</h2>
                <p :if={@record} class="eh-caption" style="font-size: 12px">
                  {@record.by}, <span class="k-mono">{Format.when_(@record.at, @now)}</span>
                </p>
                <p
                  :if={@record && @record.note != ""}
                  class="k-well"
                  style="padding: 10px 12px; font-size: 13px; color: var(--text-secondary)"
                >
                  {@record.note}
                </p>
              </div>
            <% _pending -> %>
              <h2 class="k-h3">Your decision</h2>
              <.form for={%{}} as={:decision} id="decision-form" phx-submit="decide">
                <div style="display: flex; flex-direction: column; gap: 14px">
                  <div>
                    <label class="k-label" for="eng-note">Note</label>
                    <textarea
                      class="textarea"
                      id="eng-note"
                      name="decision[note]"
                      rows="4"
                      readonly={!@engineer?}
                    >{@note}</textarea>
                  </div>
                  <p
                    :if={@decision && @decision[:error]}
                    id="decision-error"
                    style="font-size: 12px; color: var(--error-ink)"
                  >
                    {@decision.error}
                  </p>
                  <div
                    :if={@engineer?}
                    style="display: grid; grid-template-columns: 1fr 1fr; gap: 10px"
                  >
                    <button
                      class="btn btn-primary"
                      type="submit"
                      name="outcome"
                      value="approve"
                      id="approve"
                      title="The rules price the line at once"
                    >
                      Approve line
                    </button>
                    <button
                      class="btn btn-danger"
                      type="submit"
                      name="outcome"
                      value="reject"
                      id="reject"
                      title="The line goes back to the estimator, with your note"
                    >
                      Reject line
                    </button>
                  </div>
                </div>
              </.form>
          <% end %>

          <div class="k-line"></div>
          <div style="display: flex; justify-content: space-between; align-items: baseline">
            <div style="display: flex; flex-direction: column; gap: 2px">
              <span class="k-ink-2" style="font-size: 13px">{price_head(@outcome)}</span>
              <span class="eh-caption" style="font-size: 12px">
                {@doorsets} doorsets · <span class="k-mono">{@crew_hours}</span> crew hours
              </span>
            </div>
            <span
              class={if @outcome == :rejected, do: "k-ink-3", else: "k-ink"}
              style="font-size: 24px; font-weight: 500; letter-spacing: -0.015em"
              id="price-if-approved"
            >
              {Format.money(@price)}
            </span>
          </div>
        </section>
      </div>
    </main>
    """
  end

  defp reason(line) do
    Enum.find(line.evaluation.reasons, &(&1.kind == :non_standard)) ||
      Enum.find(line.referred_with || [], &(&1.kind == :non_standard))
  end

  defp number(nil), do: nil

  defp number(value) do
    case Integer.parse(value) do
      {n, _rest} -> n
      :error -> nil
    end
  end

  # What the engineer decided of the line, unless it waits for an engineer again.
  defp outcome(%{progress: :with_engineer}), do: :pending
  defp outcome(%{decision: decision}) when decision in [:approved, :rejected], do: decision
  defp outcome(%{progress: progress}) when progress in [:approved, :priced], do: :approved
  defp outcome(%{progress: :with_estimator}), do: :rejected
  defp outcome(_line), do: :pending

  # Who decided, when, and their note, as the quote keeps them.
  defp recorded(%{decided_at: %DateTime{} = at} = line, names) do
    %{by: Map.get(names, line.decided_by, "An engineer"), at: at, note: line.decision_note || ""}
  end

  defp recorded(_line, _names), do: nil

  defp status(:approved), do: "Priced"
  defp status(:rejected), do: "With an estimator"
  defp status(_pending), do: "With an engineer"

  defp price_head(:approved), do: "Priced by the rules"
  defp price_head(:rejected), do: "Not priced"
  defp price_head(_pending), do: "If approved"

  defp title(line, %{attribute: attribute}, value) when is_integer(value) do
    what = if attribute == "height_mm", do: "higher", else: "wider"
    fire = QuoteView.setting(line, "fire_rating")

    leaves =
      if QuoteView.setting(line, "leaves") == "double", do: "double leaf", else: "single leaf"

    fire = if fire in [nil, "none"], do: "a", else: "an #{fire}"
    "#{value} mm is #{what} than standard for #{fire} #{leaves}"
  end

  defp title(_line, _reason, _value), do: "Non-standard"

  # The rule's bands on 800 px, from 400 below the standard limit to 200 past the engineering one.
  defp band(%{standard_max: std, engineering_max: eng, attribute: attribute}, value)
       when is_integer(std) and is_integer(eng) and is_integer(value) do
    lo = std - 400
    hi = eng + 200
    x = fn v -> round((v - lo) / (hi - lo) * @width) end
    what = if attribute == "height_mm", do: "Height", else: "Width"

    ticks =
      lo
      |> Stream.iterate(&(&1 + 200))
      |> Enum.take_while(&(&1 <= hi))
      |> Enum.map(fn v -> tick(v, x.(v), lo, hi) end)

    %{
      std_x: x.(std),
      eng_x: x.(eng),
      x: x.(value),
      ticks: ticks,
      margin: margin(value, std, eng),
      label:
        "#{what} bands: standard to #{std} mm, engineer to #{eng} mm, not made above. " <>
          "The line asks for #{value} mm."
    }
  end

  defp band(_rule, _value), do: nil

  defp tick(v, _px, lo, _hi) when v == lo,
    do: %{label: "#{v}", line_x: 0.5, style: "position: absolute; left: 0"}

  defp tick(v, _px, _lo, hi) when v == hi,
    do: %{label: "#{v} mm", line_x: @width - 0.5, style: "position: absolute; right: 0"}

  defp tick(v, px, _lo, _hi),
    do: %{
      label: "#{v}",
      line_x: px,
      style: "position: absolute; left: #{px}px; transform: translateX(-50%)"
    }

  defp margin(value, _std, eng) when value <= eng, do: "#{eng - value} mm under the limit"
  defp margin(value, _std, eng), do: "#{value - eng} mm over the limit"

  # What the rules checked and passed, one line each: the other ranges, the parts rules added,
  # how sure the reading was.
  defp passes(line, reason) do
    ranges =
      for rule <- Catalogue.rules(),
          rule.type == :range,
          rule.id != (reason && reason.rule),
          applies?(rule, line),
          value = QuoteView.setting(line, rule.attribute),
          value != nil do
        what = if rule.attribute == "height_mm", do: "Height", else: "Width"
        {"#{what} #{value} mm, standard", rule.id}
      end

    added =
      line.evaluation.components
      |> Enum.map(& &1.rule)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.map(fn
        "fire_rated_needs_seals_and_closer" = id -> {"Seals and certified closer added", id}
        id -> {"#{Catalogue.rule(id)[:label] || id}", id}
      end)

    sure =
      case for(f <- line.fields, f.given_by == :read, f.value != nil, do: f.confidence) do
        [] ->
          []

        confidences ->
          [
            {"Every field read at #{Enum.min(confidences)}% or more",
             "min_confidence #{Catalogue.terms().min_confidence}"}
          ]
      end

    ranges ++ added ++ sure
  end

  defp applies?(rule, line) do
    Enum.all?(rule.when, fn {attribute, values} ->
      QuoteView.setting(line, attribute) in values
    end)
  end
end
