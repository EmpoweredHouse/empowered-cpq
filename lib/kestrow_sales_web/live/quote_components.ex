defmodule KestrowSalesWeb.QuoteComponents do
  @moduledoc """
  The pieces the quote's screens share, as the Sales design draws them: the header with its
  breadcrumb, the promise pill, the stage tracker, and screen 3, the quote priced: its line and
  components, the price, the site and dates, and the installation window.
  """
  use KestrowSalesWeb, :html

  alias KestrowSalesWeb.{Format, Icons, QuoteView}

  @doc "The breadcrumb, `Pipeline / KQ-0147`, and more crumbs after it."
  attr :quote, :map, required: true
  slot :inner_block

  def crumbs(assigns) do
    ~H"""
    <p class="eh-record" style="font-size: 11px">
      <.link navigate={~p"/"}>Pipeline</.link> / {render_slot(@inner_block) || @quote.reference}
    </p>
    """
  end

  @doc "A detail page's open promise, top right: due when, the time left, the bar."
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :pill, :map, required: true
  attr :class, :string, default: nil
  attr :grow, :boolean, default: false, doc: "the bar grows in, as send and decide draws it"

  def promise_pill(assigns) do
    ~H"""
    <div class={["k-promise-pill", @class]} id={@id}>
      <div style="display: flex; justify-content: space-between; align-items: baseline; gap: 12px">
        <span>{@label}, due <span class="k-mono">{@pill.due}</span></span>
        <span class={@pill.text_cls}>{@pill.text}</span>
      </div>
      <span class={["k-meter", @pill.meter]}><i
        class={@grow && "k-grow"}
        style={"width: #{@pill.pct}%"}
      ></i></span>
    </div>
    """
  end

  @doc "The stages from received to handed over: the quote screen's only status."
  attr :quote, :map, required: true
  attr :now, DateTime, required: true

  def stages(assigns) do
    assigns = assign(assigns, :s, QuoteView.stages(assigns.quote, assigns.now))

    ~H"""
    <ol class="k-stages" aria-label="Stages" id="stages">
      <li class="k-stage is-done">
        <span class="k-stage-dot"></span>Received<span class="eh-record" style="font-size: 11px">{@s.received}</span>
      </li>
      <li class="k-stage-line is-done" aria-hidden="true"></li>
      <li class="k-stage is-done">
        <span class="k-stage-dot"></span>Prefilled<span class="eh-record" style="font-size: 11px">{@s.read}</span>
      </li>
      <li class="k-stage-line is-done" aria-hidden="true"></li>
      <li class={["k-stage", elem(@s.review, 0)]}>
        <span class="k-stage-dot"></span>In review<span class="eh-record" style="font-size: 11px">{elem(
          @s.review,
          1
        )}</span>
      </li>
      <li class="k-stage-line is-done" aria-hidden="true"></li>
      <li class={["k-stage", @s.priced_cls]}>
        <span class="k-stage-dot"></span>Priced<span class="eh-record" style="font-size: 11px">{@s.priced}</span>
      </li>
      <li class={["k-stage-line", Enum.at(@s.lines, 0)]} aria-hidden="true"></li>
      <li class={["k-stage", @s.sent_cls]}><span class="k-stage-dot"></span>Sent</li>
      <li class={["k-stage-line", Enum.at(@s.lines, 1)]} aria-hidden="true"></li>
      <li class={["k-stage", @s.answer_cls]}><span class="k-stage-dot"></span>{@s.answer}</li>
      <li class={["k-stage-line", Enum.at(@s.lines, 2)]} aria-hidden="true"></li>
      <li class={["k-stage", @s.handed_cls]}><span class="k-stage-dot"></span>Handed over</li>
    </ol>
    """
  end

  @doc """
  Screen 3: the quote, priced. `estimate` is the installation window's state: `:idle`,
  `:asking`, `{:failed, message}`; `site_form` the form of the site and dates while it is open.
  """
  attr :quote, :map, required: true
  attr :now, DateTime, required: true
  attr :person, :map, required: true
  attr :estimate, :any, required: true
  attr :site_form, :any, required: true
  attr :site_error, :string, default: nil
  attr :request, :map, default: nil

  def quote_screen(assigns) do
    quote = assigns.quote

    assigns =
      assign(assigns,
        price: QuoteView.price(quote),
        est: QuoteView.estimate(quote),
        confirmed?: QuoteView.site_confirmed?(quote),
        open?: quote.status in [:received, :read, :in_review, :priced],
        sent?: quote.status not in [:received, :read, :in_review, :priced],
        estimator?: assigns.person.estimator?,
        route: QuoteView.route(quote.route)
      )

    ~H"""
    <main
      class="k-page"
      id="quote"
      style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 16px 32px 20px"
    >
      <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
        <div style="display: flex; flex-direction: column; gap: 4px; min-width: 0">
          <.crumbs quote={@quote} />
          <h1 class="k-title">{@quote.customer_name}</h1>
          <p class="eh-caption" style="display: flex; align-items: center; gap: 8px">
            <span class="k-ref">{@quote.reference}</span><span>·</span>
            <span>{QuoteView.site(@quote)}</span><span>·</span>
            <span>{QuoteView.from(@quote, @now)}</span>
          </p>
        </div>
        <div style="display: flex; align-items: center; gap: 10px">
          <.link id="view-inquiry" class="btn btn-ghost" navigate={~p"/inquiries/#{@quote.quote_id}"}>
            View inquiry
          </.link>
          <.link
            :if={@quote.earliest_start || @sent?}
            id="to-send"
            class="btn btn-primary k-rise"
            navigate={~p"/quotes/#{@quote.quote_id}/send"}
          >
            {if @sent?, do: "Send and decide", else: "Send quote"}<Icons.arrow />
          </.link>
          <button
            :if={!(@quote.earliest_start || @sent?)}
            id="send-disabled"
            class="btn"
            type="button"
            disabled
            title="Needs an installation estimate first"
          >
            Send quote
          </button>
        </div>
      </div>

      <.stages quote={@quote} now={@now} />

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: minmax(0, 1fr) 404px; align-items: start; gap: 16px">
        <div style="display: flex; flex-direction: column; gap: 12px; min-width: 0">
          <section
            :for={line <- @quote.lines}
            class="k-card"
            id={"line-#{line.line_id}"}
            style="display: flex; flex-direction: column; gap: 16px; padding: 20px 24px 12px"
            aria-label={"Line #{line.line_id}"}
          >
            <div style="display: flex; align-items: flex-start; justify-content: space-between; gap: 16px">
              <div style="display: flex; flex-direction: column; gap: 4px">
                <h2 class="k-h2">{QuoteView.line_title(line)}</h2>
                <p class="eh-caption">
                  <span class="k-mono k-ink-2">{QuoteView.size(line)}</span> · {QuoteView.spec(line)}
                </p>
              </div>
              <span class={["badge", elem(@route, 1)]} title={elem(@route, 2)}>{elem(@route, 0)}</span>
            </div>
            <table class="k-table k-table-roomy" aria-label="Components">
              <thead>
                <tr>
                  <th>SKU</th>
                  <th>Component</th>
                  <th class="num">Qty</th>
                  <th class="num">Amount</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={c <- QuoteView.components(line)} class={c.rule && "is-rule"}>
                  <td class="sku">{c.sku}</td>
                  <td>
                    <span style="display: flex; align-items: center; gap: 8px">
                      <span>{c.label}</span>
                      <span
                        :if={c.rule}
                        class="badge badge-success"
                        style="padding: 3px 6px; font-size: 9px"
                        title={c.rule_title}
                      >
                        Rule
                      </span>
                    </span>
                  </td>
                  <td class="num">{c.qty}</td>
                  <td class="num" style="color: var(--text-primary)">{c.amount}</td>
                </tr>
              </tbody>
            </table>
          </section>
        </div>

        <div style="display: flex; flex-direction: column; gap: 12px; min-height: 0">
          <section
            class="k-card"
            id="price"
            style="display: flex; flex-direction: column; gap: 10px; padding: 16px 20px"
            aria-label="Price"
          >
            <div style="display: flex; justify-content: space-between; align-items: baseline">
              <h2 class="k-h3">Price</h2>
              <span :if={@price.unit} class="eh-caption" style="font-size: 12px">
                <span class="k-mono">{@price.unit}</span> a doorset
              </span>
            </div>
            <dl style="display: flex; flex-direction: column; gap: 6px">
              <div
                class="k-rise"
                style="--i: 1; display: flex; justify-content: space-between; font-size: 13px"
              >
                <dt class="k-ink-2">Components</dt>
                <dd class="k-mono k-ink">{@price.components}</dd>
              </div>
              <div
                class="k-rise"
                style="--i: 2; display: flex; justify-content: space-between; font-size: 13px"
              >
                <dt class="k-ink-2">
                  Labour, <span class="k-mono">{@price.hours} h × {@price.rate}</span>
                </dt>
                <dd class="k-mono k-ink">{@price.labour}</dd>
              </div>
              <div
                class="k-rise"
                style="--i: 3; display: flex; justify-content: space-between; font-size: 13px"
              >
                <dt class="k-ink-2">Margin, <span class="k-mono">{@price.margin_percent}%</span></dt>
                <dd class="k-mono k-ink">{@price.margin}</dd>
              </div>
            </dl>
            <span class="k-line k-grow" style="--i: 4"></span>
            <div style="display: flex; justify-content: space-between; align-items: baseline">
              <span class="k-ink-2" style="font-size: 13px">Total</span>
              <span
                class="k-drop"
                id="total"
                style="--i: 6; font-size: 34px; font-weight: 500; letter-spacing: -0.02em; line-height: 1.1; color: var(--text-primary)"
              >
                {@price.total}
              </span>
            </div>
          </section>

          <section
            class="k-card"
            id="site"
            style="display: flex; flex-direction: column; gap: 8px; padding: 14px 20px"
            aria-label="Site and dates"
          >
            <div style="display: flex; justify-content: space-between; align-items: center">
              <h2 class="k-h3">Site and dates</h2>
              <span :if={@confirmed?} style="display: flex; align-items: center; gap: 8px">
                <span class="badge" id="site-confirmed">
                  Confirmed{confirmed_at(@quote.site_confirmed_at, @now)}
                </span>
                <button
                  :if={@open? and @estimator? and !@site_form}
                  id="edit-site"
                  class="btn btn-ghost btn-sm"
                  type="button"
                  phx-click="edit_site"
                  style="height: 24px; padding: 0 6px"
                >
                  Edit
                </button>
              </span>
              <span :if={!@confirmed?} class="badge badge-outline">Not confirmed</span>
            </div>
            <p :if={@confirmed? and !@site_form} style="font-size: 13px; color: var(--text-secondary)">
              {QuoteView.site(@quote)} · <span class="k-mono">{QuoteView.wanted(@quote)}</span>
            </p>
            <.site_form
              :if={@site_form}
              form={@site_form}
              error={@site_error}
              confirmed?={@confirmed?}
              estimator?={@estimator?}
              columns="72px 1fr 1fr"
            />
          </section>

          <section
            class="k-card"
            id="installation"
            style="display: flex; flex-direction: column; gap: 12px; padding: 16px 20px 20px"
            aria-label="Installation window"
          >
            <div style="display: flex; justify-content: space-between; align-items: center">
              <h2 class="k-h3">Installation window</h2>
              <span :if={!@est and @estimate != :asking} class="badge">Not asked</span>
              <span :if={@estimate == :asking} class="badge">Asking</span>
              <span
                :if={@est != nil and @estimate != :asking}
                class="badge badge-outline k-drop"
                title="A planner confirms a window only after the customer accepts"
              >
                Estimate
              </span>
            </div>

            <%= cond do %>
              <% @estimate == :asking -> %>
                <p class="eh-caption" style="font-size: 12px">Asking field service…</p>
                <span class="k-meter" style="height: 3px">
                  <i class="k-progress" style="width: 100%; background: var(--accent-mark)"></i>
                </span>
                <span class="k-well" style="height: 28px; width: 70%"></span>
                <span class="k-well" style="height: 14px; width: 50%"></span>
              <% @est -> %>
                <p class="k-h2 k-rise" style="--i: 1" id="estimate-range">{@est.range}</p>
                <p class="eh-caption k-rise" style="--i: 2; font-size: 12px">
                  Limited by {@est.by} · <span class="k-mono">{@est.installers}</span>
                  qualified installers<span :if={@quote.estimated_at}> · recorded <span class="k-mono">{Format.when_(
                    @quote.estimated_at,
                    @now
                  )}</span></span>
                </p>
                <figure
                  class="k-fade"
                  style="--i: 3; display: flex; flex-direction: column; gap: 6px; margin-top: 6px"
                >
                  <span class="k-window" aria-hidden="true">
                    <span
                      class="k-window-wanted"
                      style={"left: #{@est.wanted_left}%; width: #{@est.wanted_width}%"}
                    ></span>
                    <span
                      class="k-window-est k-grow"
                      style={"left: #{@est.est_left}%; width: #{@est.est_width}%; --i: 5"}
                    ></span>
                  </span>
                  <figcaption class="eh-caption" style="font-size: 12px">
                    Wanted <span class="k-mono">{@est.wanted}</span>
                    · estimate <span class="k-mono">{@est.short}</span>
                  </figcaption>
                </figure>
              <% true -> %>
                <p class="eh-caption" style="font-size: 12px" id="ask-line">
                  {if @request,
                    do: QuoteView.ask_line(@request),
                    else: "Confirm the site and dates first: field service needs where and when."}
                </p>
                <p
                  :if={match?({:failed, _}, @estimate)}
                  id="estimate-failed"
                  class="k-rise"
                  style="font-size: 12px; color: var(--error-ink)"
                >
                  {elem(@estimate, 1)}
                </p>
                <button
                  :if={@confirmed? and @estimator?}
                  id="check-window"
                  class="btn btn-primary"
                  type="button"
                  phx-click="check_window"
                  style="align-self: flex-start; margin-top: 4px"
                >
                  Check installation window
                </button>
                <button
                  :if={!@confirmed? or !@estimator?}
                  class="btn"
                  type="button"
                  disabled
                  style="align-self: flex-start; margin-top: 4px"
                  title="Confirm the site and dates first"
                >
                  Check installation window
                </button>
            <% end %>
          </section>
        </div>
      </div>
    </main>
    """
  end

  @doc """
  The form of the site and the dates, as a quote's screen and the estimator's task show it:
  site, postcode, from, to (`dd/mm/yyyy`), and Confirm.
  """
  attr :form, :any, required: true
  attr :error, :string, default: nil
  attr :confirmed?, :boolean, default: false
  attr :estimator?, :boolean, default: true
  attr :columns, :string, default: "1fr 1fr 1fr"
  attr :button, :string, default: "btn btn-primary btn-sm"
  attr :hint, :string, default: nil
  attr :mono, :boolean, default: true, doc: "the dates in mono, as the quote's screen has them"

  def site_form(assigns) do
    ~H"""
    <.form
      for={@form}
      id="site-form"
      phx-submit="confirm_site"
      class="k-rise"
      style="display: flex; flex-direction: column; gap: 8px"
    >
      <div>
        <label class="k-label" for="site-address">Site</label>
        <input
          class="input input-sm"
          id="site-address"
          name={@form[:site_address].name}
          value={@form[:site_address].value}
          readonly={!@estimator?}
        />
      </div>
      <div style={"display: grid; grid-template-columns: #{@columns}; gap: 8px"}>
        <div>
          <label class="k-label" for="site-postcode">Postcode</label>
          <input
            class="input input-sm"
            id="site-postcode"
            name={@form[:postcode].name}
            value={@form[:postcode].value}
            readonly={!@estimator?}
          />
        </div>
        <div>
          <label class="k-label" for="site-from">From</label>
          <input
            class={["input input-sm", @mono && "k-mono"]}
            id="site-from"
            placeholder="dd/mm/yyyy"
            value={Format.dmy(@form[:requested_from].value)}
            readonly={!@estimator?}
            phx-hook=".DayMonthYear"
            data-into="site-from-iso"
            autocomplete="off"
          />
          <input
            type="hidden"
            id="site-from-iso"
            name={@form[:requested_from].name}
            value={iso(@form[:requested_from].value)}
          />
        </div>
        <div>
          <label class="k-label" for="site-to">To</label>
          <input
            class={["input input-sm", @mono && "k-mono"]}
            id="site-to"
            placeholder="dd/mm/yyyy"
            value={Format.dmy(@form[:requested_to].value)}
            readonly={!@estimator?}
            phx-hook=".DayMonthYear"
            data-into="site-to-iso"
            autocomplete="off"
          />
          <input
            type="hidden"
            id="site-to-iso"
            name={@form[:requested_to].name}
            value={iso(@form[:requested_to].value)}
          />
        </div>
      </div>
      <p :if={@hint} class="eh-caption" style="font-size: 12px">
        Read: <span class="k-quote">{@hint}</span>
      </p>
      <p :if={@error} id="site-error" class="k-rise" style="font-size: 12px; color: var(--error-ink)">
        {@error}
      </p>
      <span :if={@estimator?} style="display: flex; gap: 8px">
        <button class={@button} type="submit" id="confirm-site">Confirm site and dates</button>
        <button
          :if={@confirmed?}
          class="btn btn-ghost btn-sm"
          type="button"
          phx-click="cancel_site"
          id="cancel-site"
        >
          Cancel
        </button>
      </span>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".DayMonthYear">
        // The design writes dates dd/mm/yyyy; the form sends them ISO 8601, as the contract reads them.
        export default {
          mounted() {
            const into = document.getElementById(this.el.dataset.into)
            this.el.addEventListener("input", () => {
              const m = this.el.value.trim().match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/)
              into.value = m ? `${m[3]}-${m[2].padStart(2, "0")}-${m[1].padStart(2, "0")}` : this.el.value
            })
          }
        }
      </script>
    </.form>
    """
  end

  @doc "` 08:36`, ` 24 Nov`: when the site was confirmed, after the word Confirmed."
  @spec confirmed_at(DateTime.t() | nil, DateTime.t()) :: String.t()
  def confirmed_at(nil, _now), do: ""
  def confirmed_at(at, now), do: " " <> Format.when_(at, now)

  defp iso(%Date{} = date), do: Date.to_iso8601(date)
  defp iso(text) when is_binary(text), do: text
  defp iso(_none), do: ""

  @doc "The site form's values for `quote`: what is confirmed, else what the inquiry said."
  @spec site_values(map()) :: map()
  def site_values(quote) do
    %{
      "site_address" => quote.site_address || quote.site_hint || "",
      "postcode" => quote.postcode || "",
      "requested_from" => quote.requested_from || quote.requested_from_hint,
      "requested_to" => quote.requested_to || quote.requested_to_hint
    }
  end
end
