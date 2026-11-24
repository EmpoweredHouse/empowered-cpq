defmodule KestrowSalesWeb.SendComponents do
  @moduledoc """
  Screen 6 of the Sales design, send and decide: the quote as the customer gets it, and three
  numbered steps, send, the customer's answer and the handover to field service, which are the
  page's one timeline; under them, the order as field service reports it, read as the person
  signed in and never kept here.
  """
  use KestrowSalesWeb, :html

  import KestrowSalesWeb.QuoteComponents, only: [promise_pill: 1]

  alias KestrowSales.Clock
  alias KestrowSalesWeb.{Format, Icons, QuoteView}

  @doc """
  The screen. `handover` is the page's own state of the handover: `:idle`, `:handing` or
  `{:failed, reason}`; `order` what field service last answered: `nil`, `:reading`,
  `{:ok, status, read_at}` or `{:error, last_read_at}`.
  """
  attr :quote, :map, required: true
  attr :now, DateTime, required: true
  attr :person, :map, required: true
  attr :handover, :any, required: true
  attr :order, :any, required: true
  attr :decline_form, :any, default: nil
  attr :error, :string, default: nil

  def send_screen(assigns) do
    quote = assigns.quote
    status = quote.status
    handing? = assigns.handover == :handing

    assigns =
      assign(assigns,
        sent?: status not in [:priced],
        accepted?: status in [:accepted, :handed_over],
        handed?: status == :handed_over,
        declined?: status == :declined,
        failed?: match?({:failed, _}, assigns.handover),
        handing?: handing?,
        contact: quote.contact_name || "the customer",
        ko: quote.order_reference,
        pill: QuoteView.fourteen_day_pill(quote, assigns.now),
        # Until it is sent, the day it would be valid until if sent now, as the quote dates it:
        # through the day before it lapses, London's.
        valid: Format.date(quote.valid_until || Date.add(Clock.date(assigns.now), 13)),
        estimate:
          if(quote.earliest_start,
            do: "from #{Format.date(quote.earliest_start)}, estimated",
            else: "to be estimated"
          ),
        estimator?: assigns.person.estimator?,
        progress: progress(assigns.order)
      )

    assigns =
      assign(assigns,
        handover_line: handover_line(assigns),
        window_change: assigns.progress && window_change(assigns.progress.status, quote)
      )

    ~H"""
    <main
      class="k-page"
      id="send"
      style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 16px 32px 20px"
    >
      <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
        <div style="display: flex; flex-direction: column; gap: 4px; min-width: 0">
          <p class="eh-record" style="font-size: 11px">
            <.link navigate={~p"/"}>Pipeline</.link>
            / <.link navigate={~p"/quotes/#{@quote.quote_id}"}>{@quote.reference}</.link>
            / Send and decide
          </p>
          <h1 class="k-title">{@quote.customer_name}</h1>
          <p class="eh-caption" style="display: flex; align-items: center; gap: 8px">
            <span class={["badge", (@accepted? or @handed?) && "badge-success"]} id="status-badge">
              {status_label(@quote.status)}
            </span>
            <span class="k-ref">{@quote.reference}</span><span>·</span>
            <span>{QuoteView.site(@quote)}</span><span>·</span>
            <span class="k-mono k-ink-2">{Format.money(@quote.total)}</span>
          </p>
        </div>
        <.promise_pill
          :if={@pill}
          id="answer-promise"
          class="k-rise"
          label="14-day promise"
          pill={@pill}
          grow
        />
      </div>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 420px minmax(0, 1fr); gap: 16px">
        <section
          class="k-card"
          style="display: flex; flex-direction: column; padding: 14px; min-height: 0"
          aria-label="The quote, as the customer receives it"
          id="document"
        >
          <h2 class="k-h3" style="padding: 4px 6px 12px">The quote, as the customer gets it</h2>
          <article
            class="k-well"
            style="flex: 1; display: flex; flex-direction: column; gap: 14px; padding: 22px 24px; background: var(--surface-3)"
          >
            <div style="display: flex; justify-content: space-between; align-items: flex-start">
              <div style="display: flex; align-items: center; gap: 8px; font-weight: 500; font-size: 14px">
                <Icons.doorset size={18} /> Kestrow &amp; Sons Ltd
              </div>
              <span class="eh-eyebrow" style="font-size: 10px">Quotation {@quote.reference}</span>
            </div>
            <div style="display: flex; flex-direction: column; gap: 2px; font-size: 13px">
              <span class="k-ink">For {@quote.customer_name}</span>
              <span :if={@quote.contact_name} class="k-ink-2">
                Attention: {Enum.join(
                  Enum.reject([@quote.contact_name, @quote.contact_role], &is_nil/1),
                  ", "
                )}
              </span>
              <span class="k-ink-2">Site: {QuoteView.site(@quote)}</span>
            </div>
            <div class="k-line"></div>
            <div :for={line <- @quote.lines} style="display: flex; flex-direction: column; gap: 6px">
              <div style="display: flex; justify-content: space-between; gap: 12px; font-size: 13px">
                <span class="k-ink">{QuoteView.line_title(line)}, {QuoteView.size(line)}</span>
                <span class="k-mono k-ink">{Format.money(line.evaluation.line_price)}</span>
              </div>
              <p style="font-size: 12px; line-height: 1.5; color: var(--text-secondary)">
                {QuoteView.description(line)}
              </p>
            </div>
            <div class="k-line"></div>
            <dl style="display: flex; flex-direction: column; gap: 6px; font-size: 12px">
              <div style="display: flex; justify-content: space-between">
                <dt class="k-ink-3">Installation</dt>
                <dd class="k-ink-2">{@estimate}</dd>
              </div>
              <div style="display: flex; justify-content: space-between">
                <dt class="k-ink-3">Window</dt>
                <dd class="k-ink-2">confirmed by our planner once you accept</dd>
              </div>
              <div style="display: flex; justify-content: space-between">
                <dt class="k-ink-3">Valid until</dt>
                <dd class="k-ink-2">{@valid}</dd>
              </div>
            </dl>
            <div style="flex: 1"></div>
            <div style="display: flex; justify-content: space-between; align-items: baseline; padding-top: 10px; border-top: 1px solid var(--border-soft)">
              <span style="font-size: 13px; color: var(--text-secondary)">Total, no discounts</span>
              <span style="font-size: 26px; font-weight: 500; letter-spacing: -0.02em; color: var(--text-primary)">
                {Format.money(@quote.total)}
              </span>
            </div>
          </article>
        </section>

        <div style="display: flex; flex-direction: column; gap: 10px; min-height: 0">
          <section
            class="k-card"
            id="step-send"
            style="display: flex; align-items: center; gap: 16px; padding: 14px 18px"
            aria-label="Send the quote"
          >
            <.step_number n="1" cls={if @sent?, do: "k-well badge-success", else: "k-well k-ink"} />
            <div style="flex: 1; display: flex; flex-direction: column; gap: 2px">
              <h2 class="k-h3">Send the quote</h2>
              <p class="eh-caption" style="font-size: 12px">
                {if @sent?,
                  do: "To #{@contact}, valid until #{@valid}",
                  else: "To #{@contact}, valid for 14 days"}
              </p>
            </div>
            <button
              :if={!@sent? and @estimator?}
              id="send-quote"
              class="btn btn-primary"
              type="button"
              phx-click="send_quote"
              disabled={is_nil(@quote.earliest_start)}
            >
              Send quote
            </button>
            <span :if={@sent? and @quote.sent_at} class="badge k-drop">
              Sent {Format.when_(@quote.sent_at, @now)}
            </span>
          </section>

          <section
            class="k-card"
            id="step-answer"
            style="display: flex; flex-direction: column; gap: 12px; padding: 14px 18px"
            aria-label="The customer's answer"
          >
            <div style="display: flex; align-items: center; gap: 16px">
              <.step_number
                n="2"
                cls={
                  cond do
                    @accepted? or @declined? -> "k-well badge-success"
                    @sent? -> "k-well k-ink"
                    true -> "k-well k-ink-3"
                  end
                }
              />
              <div style="flex: 1; display: flex; flex-direction: column; gap: 2px">
                <h2 class="k-h3">The customer's answer</h2>
                <p class="eh-caption" style="font-size: 12px" id="answer-line">
                  {answer_line(@quote, @contact, @now)}
                </p>
              </div>
              <span
                :if={@quote.status == :sent and @estimator? and !@decline_form and !@handing?}
                style="display: flex; gap: 8px"
                class="k-rise"
              >
                <button id="open-decline" class="btn" type="button" phx-click="open_decline">
                  Record decline
                </button>
                <button id="accept" class="btn btn-primary" type="button" phx-click="accept">
                  Record acceptance
                </button>
              </span>
              <span :if={@accepted?} class="badge badge-success k-drop">
                <span class="badge-dot"></span>Accepted{if @ko, do: " · #{@ko}"}
              </span>
              <span :if={@declined?} class="badge k-drop">Declined</span>
            </div>
            <.form
              :if={@quote.status == :sent and @decline_form}
              for={@decline_form}
              id="decline-form"
              phx-submit="decline"
              class="k-rise"
              style="display: flex; gap: 8px; padding-left: 42px"
            >
              <label class="k-label" for="decline-note" style="position: absolute; left: -9999px">
                Why they declined
              </label>
              <input
                class="input input-sm"
                id="decline-note"
                name={@decline_form[:note].name}
                value={@decline_form[:note].value}
                placeholder="Why they declined, if they said (optional)"
              />
              <button class="btn btn-sm" type="button" phx-click="close_decline">Cancel</button>
              <button class="btn btn-sm btn-primary" type="submit" id="decline">Record decline</button>
            </.form>
            <p
              :if={@error}
              id="answer-error"
              class="k-rise"
              style="font-size: 12px; color: var(--error-ink); padding-left: 42px"
            >
              {@error}
            </p>
          </section>

          <section
            class="k-card"
            id="step-handover"
            style="display: flex; flex-direction: column; gap: 12px; padding: 14px 18px"
            aria-label="Hand over to field service"
          >
            <div style="display: flex; align-items: center; gap: 16px">
              <.step_number
                n="3"
                cls={
                  cond do
                    @handed? -> "k-well badge-success"
                    @accepted? -> "k-well k-ink"
                    true -> "k-well k-ink-3"
                  end
                }
              />
              <div style="flex: 1; display: flex; flex-direction: column; gap: 2px">
                <h2 class="k-h3">Hand over to field service</h2>
                <p class="eh-caption" style="font-size: 12px" id="handover-line">
                  {@handover_line}
                </p>
              </div>
              <span :if={@handed?} class="badge badge-success k-drop">Handed over</span>
              <span :if={!@handed? and @failed?} class="badge badge-error k-drop">Failed</span>
              <span :if={!@handed? and !@failed? and @accepted?} class="badge k-drop">Pending</span>
              <button
                :if={@quote.status == :accepted and !@handing? and !@failed? and @estimator?}
                id="hand-over"
                class="btn btn-sm"
                type="button"
                phx-click="retry"
              >
                Hand over
              </button>
            </div>
            <div :if={@handing?} style="padding-left: 42px">
              <span class="k-meter" style="display: block; height: 3px">
                <i class="k-progress" style="width: 100%; background: var(--accent-mark)"></i>
              </span>
            </div>
            <div
              :if={@failed? and !@handing?}
              id="handover-failed"
              class="k-rise"
              style="margin-left: 42px; display: flex; align-items: center; gap: 14px; padding: 12px 14px; border-radius: 8px; background: var(--error-soft); border: 1px solid var(--error-border)"
            >
              <svg
                width="18"
                height="18"
                viewBox="0 0 24 24"
                fill="none"
                stroke-width="1.6"
                aria-hidden="true"
                style="stroke: var(--error-ink)"
              >
                <circle cx="12" cy="12" r="9"></circle><path d="M12 7.5v5.5M12 16.2v.3"></path>
              </svg>
              <div style="flex: 1; display: flex; flex-direction: column; gap: 2px">
                <p style="font-size: 13px; color: var(--error-ink)">{failure(elem(@handover, 1))}</p>
                <p style="font-size: 12px; color: var(--text-secondary)">
                  Nothing was handed over. A retry sends the same order once.
                </p>
              </div>
              <button :if={@estimator?} id="retry" class="btn btn-sm" type="button" phx-click="retry">
                Retry handover
              </button>
            </div>
          </section>

          <section
            class="k-card"
            id="order"
            style="display: flex; flex-direction: column; gap: 14px; padding: 16px 18px"
            aria-label="The order, as field service reports it"
          >
            <div style="display: flex; align-items: center; justify-content: space-between; gap: 12px; min-height: 30px">
              <div style="display: flex; align-items: center; gap: 10px">
                <h2 class="k-h3">{if @ko, do: "Order #{@ko}", else: "The order"}</h2>
                <span
                  :if={@progress}
                  class="badge badge-success k-drop"
                  title="The latest stage field service reports"
                  id="order-stage"
                >
                  {humanize(@progress.status.stage)}
                </span>
              </div>
              <span :if={@handed?} style="display: flex; align-items: center; gap: 10px">
                <span :if={@progress} class="eh-record" style="font-size: 11px">
                  read at {Format.time(@progress.read_at)}
                </span>
                <button
                  id="refresh"
                  class="btn btn-ghost btn-sm"
                  type="button"
                  phx-click="refresh"
                  title="Read the order again from field service"
                >
                  <Icons.again direction={:forward} />Refresh
                </button>
              </span>
            </div>
            <p :if={!@handed?} class="eh-caption" style="font-size: 13px">
              {if @declined?, do: "No order: the customer declined.", else: "Not handed over yet."}
            </p>
            <span :if={@order == :reading} class="k-meter" style="display: block; height: 3px">
              <i class="k-progress" style="width: 100%; background: var(--accent-mark)"></i>
            </span>
            <p
              :if={match?({:error, _}, @order)}
              id="order-unreachable"
              class="eh-caption"
              style="font-size: 13px; color: var(--error-ink)"
            >
              Could not read field service{last_read(@order)}
            </p>
            <dl
              :if={@progress}
              style="display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 10px"
              id="order-progress"
            >
              <div
                class="k-well k-rise"
                style="--i: 1; padding: 12px 14px; display: flex; flex-direction: column; gap: 3px"
              >
                <dt class="eh-caption" style="font-size: 12px">Window</dt>
                <dd style="font-size: 14px; color: var(--text-primary)">
                  {window(@progress.status)}
                </dd>
                <dd class="eh-caption" style="font-size: 12px">
                  {window_note(@progress.status, @now)}
                </dd>
              </div>
              <div
                class="k-well k-rise"
                style="--i: 2; padding: 12px 14px; display: flex; flex-direction: column; gap: 3px"
              >
                <dt class="eh-caption" style="font-size: 12px">Kit</dt>
                <dd style="font-size: 14px; color: var(--text-primary)">{kit(@progress.status)}</dd>
                <dd class="eh-caption" style="font-size: 12px">{kit_note(@progress.status)}</dd>
              </div>
              <div
                class="k-well k-rise"
                style="--i: 3; padding: 12px 14px; display: flex; flex-direction: column; gap: 3px"
              >
                <dt class="eh-caption" style="font-size: 12px">Crew</dt>
                <dd style="font-size: 14px; color: var(--text-primary)">{crew(@progress.status)}</dd>
                <dd class="eh-caption" style="font-size: 12px">
                  {crew_note(@progress.status, @now)}
                </dd>
              </div>
            </dl>
            <%!-- Not in the design: one quiet line when the window is not the one asked for. --%>
            <p
              :if={@window_change}
              id={elem(@window_change, 0)}
              class="eh-caption k-fade"
              style="--i: 4; font-size: 12px"
            >
              {elem(@window_change, 1)}
            </p>
          </section>
        </div>
      </div>
    </main>
    """
  end

  attr :n, :string, required: true
  attr :cls, :string, required: true

  defp step_number(assigns) do
    ~H"""
    <span
      class={@cls}
      style="width: 26px; height: 26px; flex: none; border-radius: 50%; display: grid; place-items: center; font-family: var(--mono); font-size: 12px; transition: background-color var(--dur-reveal) var(--ease), color var(--dur-reveal) var(--ease), border-color var(--dur-reveal) var(--ease)"
    >
      {@n}
    </span>
    """
  end

  defp status_label(:priced), do: "Priced"
  defp status_label(:sent), do: "Sent"
  defp status_label(:accepted), do: "Accepted"
  defp status_label(:declined), do: "Declined"
  defp status_label(:expired), do: "Lapsed"
  defp status_label(:handed_over), do: "Handed over"
  defp status_label(_other), do: "In review"

  defp answer_line(%{status: status} = quote, contact, now)
       when status in [:accepted, :handed_over],
       do: "#{contact} accepted #{at(quote.answered_at, now)}"

  defp answer_line(%{status: :declined} = quote, _contact, now),
    do: "Declined #{at(quote.answered_at, now)}: #{quote.decline_note || "no reason given"}"

  defp answer_line(%{status: :expired}, _contact, _now), do: "Lapsed unanswered"
  defp answer_line(%{status: :sent}, contact, _now), do: "Record what #{contact} answered"
  defp answer_line(_quote, _contact, _now), do: "After sending"

  defp at(nil, _now), do: ""

  defp at(time, now) do
    if Clock.date(time) == Clock.date(now),
      do: "at " <> Format.time(time),
      else: "on " <> Format.day(time)
  end

  defp handover_line(%{handed?: true, quote: %{handed_over_at: %DateTime{} = at}, now: now}),
    do: "Field service accepted it #{at(at, now)}"

  defp handover_line(%{handed?: true}), do: "Field service accepted it"
  defp handover_line(%{handing?: true}), do: "Calling field service…"
  defp handover_line(%{failed?: true, now: now}), do: "Tried at #{Format.time(now)}"
  defp handover_line(%{declined?: true}), do: "Nothing to hand over"
  defp handover_line(%{accepted?: true}), do: "Accepted, not handed over yet"
  defp handover_line(_assigns), do: "Once the customer accepts"

  defp failure(:unavailable), do: "Field service did not answer"
  defp failure(:refused), do: "EHOS gives you no access to field service"
  defp failure(:signed_out), do: "Your sign-in ended: sign in again"
  defp failure(:ehos_unavailable), do: "EHOS could not give a credential for field service"
  defp failure({:rejected, rule}), do: "Field service refused the order: #{rule}"
  defp failure({:invalid, _fields}), do: "Field service found the order incomplete"
  defp failure(_other), do: "Field service gave an answer Sales does not understand"

  defp progress({:ok, status, read_at}), do: %{status: status, read_at: read_at}
  defp progress(_order), do: nil

  defp last_read({:error, nil}), do: "."
  defp last_read({:error, at}), do: "; last read #{Format.time(at)}"

  defp humanize(nil), do: "Received"
  defp humanize(text), do: text |> String.replace("_", " ") |> String.capitalize()

  defp window(%{confirmed_from: %Date{} = from, confirmed_to: %Date{} = to}),
    do: Format.long_range(from, to)

  defp window(_status), do: "Not confirmed yet"

  defp window_note(%{confirmed_from: %Date{}} = status, now) do
    case reached(status, "window_confirmed_at") do
      nil -> "confirmed" <> confirmer(status)
      at -> "confirmed #{Format.when_(at, now)}" <> confirmer(status)
    end
  end

  defp window_note(%{status: "window_proposed", proposed_from: %Date{}}, _now),
    do: "field service proposed other dates"

  defp window_note(_status, _now), do: "a planner confirms it"

  # The window field service proposed, while it waits for the customer; else the window
  # confirmed, when it is not the one the customer asked for.
  defp window_change(
         %{status: "window_proposed", proposed_from: %Date{} = from, proposed_to: %Date{} = to},
         _quote
       ),
       do:
         {"window-proposed",
          "Field service proposed #{Format.long_range(from, to)}, waiting for the customer."}

  defp window_change(
         %{confirmed_from: %Date{} = from, confirmed_to: %Date{} = to},
         %{requested_from: %Date{} = asked_from, requested_to: %Date{} = asked_to}
       ) do
    if Date.compare(from, asked_from) == :eq and Date.compare(to, asked_to) == :eq,
      do: nil,
      else:
        {"window-moved",
         "Moved from #{Format.range_year(asked_from, asked_to)}, the dates the customer asked for."}
  end

  defp window_change(_status, _quote), do: nil

  # Field service names who confirmed it, but for its sample data; EHOS may give no name.
  defp confirmer(%{confirmed_by: %{name: name}}) when is_binary(name), do: " by " <> name
  defp confirmer(%{confirmed_by: %{}}), do: " by a planner"
  defp confirmer(_status), do: ""

  defp kit(%{kit_status: nil}), do: "Lines open"
  defp kit(%{kit_status: kit}), do: humanize(kit)

  defp kit_note(%{kit_ready_by: %Date{} = date}), do: "ready by #{Format.date(date)}"
  defp kit_note(%{kit_status: nil}), do: "field service orders the parts"
  defp kit_note(_status), do: ""

  defp crew(%{crew: [_ | _] = names}), do: Enum.join(names, ", ")
  defp crew(%{crew_assigned: true}), do: "Booked"
  defp crew(_status), do: "Not booked yet"

  defp crew_note(%{crew_assigned: true} = status, now) do
    case reached(status, "scheduled_at") do
      nil -> "booked"
      at -> "booked #{Format.when_(at, now)}"
    end
  end

  defp crew_note(_status, _now), do: "after the window"

  defp reached(%{reached: reached}, key) do
    with text when is_binary(text) <- Map.get(reached, key),
         {:ok, at, _offset} <- DateTime.from_iso8601(text) do
      at
    else
      _not_reached -> nil
    end
  end
end
