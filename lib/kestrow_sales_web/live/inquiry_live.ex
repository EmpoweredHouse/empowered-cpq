defmodule KestrowSalesWeb.InquiryLive do
  @moduledoc """
  A new inquiry, at `/inquiries/new`, and what became of it, at `/inquiries/:quote_id`: the
  customer's words, what the reading assistant read from them, and what the catalogue's rules
  made of it. An estimator receives the inquiry (`receive_inquiry`); everything after is the
  contract's own, so the page reads the quote again until its lines are routed, and reveals the
  fields one by one, then the rules, then the verdict.

  A quote still unread some seconds after it arrived is shown as the reader unavailable, since
  the reading would have come by then: the estimator fills the line by hand.
  """
  use KestrowSalesWeb, :live_view

  alias KestrowSales.{Clock, Quoting}
  alias KestrowSalesWeb.{Format, Icons, InquiryView, Refusal, SignedIn, Words}

  @every 400
  @reader_gives_up 15

  # The reveal's times, in ms, as the design's: the first field lands 450 after the reading, then
  # one each 300; checking starts 250 after the last; a rule each 360; the verdict 450 after the
  # last rule.
  @lead 450
  @per_field 300
  @to_checking 250
  @per_rule 360
  @to_verdict 450

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       now: Clock.current().now(),
       quote: nil,
       reveal: :static,
       replay: 0,
       error: nil,
       channel: "email",
       form: to_form(%{}, as: :inquiry)
     )}
  end

  @impl true
  def handle_params(_params, _uri, %{assigns: %{live_action: :new}} = socket) do
    {:noreply,
     assign(socket,
       page_title: "New inquiry",
       quote: nil,
       quote_id: Ecto.UUID.generate(),
       form: to_form(%{"customer_name" => "", "raw_text" => ""}, as: :inquiry)
     )}
  end

  def handle_params(%{"quote_id" => quote_id}, _uri, socket) do
    socket = assign(socket, :quote_id, quote_id)

    case Quoting.quote_detail(socket.assigns.actor, quote_id) do
      {:ok, quote} ->
        if connected?(socket) and waiting?(quote), do: Process.send_after(self(), :tick, @every)

        {:noreply,
         assign(socket, quote: quote, page_title: quote.reference, now: Clock.current().now())}

      {:error, reason} ->
        {:noreply,
         socket |> put_flash(:error, Refusal.message(reason)) |> push_navigate(to: ~p"/")}
    end
  end

  @impl true
  def handle_event("channel", %{"channel" => channel}, socket) when channel in ~w(email whatsapp),
    do: {:noreply, assign(socket, :channel, channel)}

  def handle_event("receive", %{"inquiry" => params}, socket) do
    params = Map.put(params, "channel", socket.assigns.channel)

    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, quote_id} <- Quoting.receive_inquiry(actor, socket.assigns.quote_id, params) do
      {:noreply, socket |> assign(:reveal, :live) |> push_patch(to: ~p"/inquiries/#{quote_id}")}
    else
      {:error, reason} ->
        {:noreply,
         assign(socket, form: to_form(params, as: :inquiry), error: Refusal.message(reason))}
    end
  end

  def handle_event("replay", _params, socket),
    do: {:noreply, assign(socket, reveal: :live, replay: socket.assigns.replay + 1)}

  @impl true
  def handle_info(:tick, socket) do
    case Quoting.quote_detail(socket.assigns.actor, socket.assigns.quote_id) do
      {:ok, quote} ->
        if waiting?(quote), do: Process.send_after(self(), :tick, @every)

        reveal =
          if socket.assigns.quote.lines == [] and quote.lines != [],
            do: :live,
            else: socket.assigns.reveal

        {:noreply, assign(socket, quote: quote, reveal: reveal, now: Clock.current().now())}

      {:error, _reason} ->
        Process.send_after(self(), :tick, @every)
        {:noreply, socket}
    end
  end

  # The page reads the quote again until its lines are read and routed.
  defp waiting?(%{status: status}), do: status in [:received, :read]

  defp phase(nil, _now), do: :idle

  defp phase(%{status: :received, lines: [], received_at: at}, now) do
    if DateTime.diff(now, at) > @reader_gives_up, do: :unavailable, else: :reading
  end

  defp phase(%{status: status}, _now) when status in [:received, :read], do: :checking
  defp phase(_quote, _now), do: :done

  @impl true
  def render(assigns) do
    quote = assigns.quote
    phase = phase(quote, assigns.now)
    fields = InquiryView.fields(if(quote && quote.lines != [], do: quote))
    rules = if quote, do: InquiryView.rules(quote), else: []
    live? = assigns.reveal == :live
    checking_at = @lead + length(fields) * @per_field + @to_checking

    assigns =
      assign(assigns,
        phase: phase,
        fields: fields,
        rules: rules,
        verdict: quote && InquiryView.verdict(quote),
        live?: live?,
        checking_at: checking_at,
        first_rule: checking_at + @per_rule,
        verdict_at: checking_at + length(rules) * @per_rule + @to_verdict,
        segments: segments(quote),
        channel: if(quote, do: Atom.to_string(quote.channel), else: assigns.channel),
        status_line: status_line(phase, quote),
        reading_line: quote && status_line(:reading, quote),
        key: "#{assigns.reveal}-#{assigns.replay}"
      )

    ~H"""
    <Layouts.shell flash={@flash} person={@person} now={@now} new_inquiry={false}>
      <main
        class="k-page"
        id="inquiry"
        phx-hook=".HoverLink"
        style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 24px 32px 24px"
      >
        <div style="display: flex; align-items: center; justify-content: space-between; gap: 24px; min-height: 40px">
          <div style="display: flex; align-items: baseline; gap: 14px">
            <h1 class="k-title">New inquiry</h1>
            <span :if={@quote} class="k-ref k-fade" style="font-size: 13px" id="reference">
              {@quote.reference}
            </span>
          </div>
          <div style="display: flex; align-items: center; gap: 14px">
            <span :if={!(@live? and @phase == :done)} class="eh-record" id="status-line">
              {@status_line}
            </span>
            <%!-- While the reveal plays, the line steps with it: reading, checking, then done. --%>
            <span :if={@live? and @phase == :done} class="eh-record k-stack" id="status-line">
              <span class="k-until" style={"animation-delay: #{@checking_at}ms"}>
                {@reading_line}
              </span>
              <span
                class="k-between"
                style={"animation-delay: #{@checking_at}ms, #{@verdict_at}ms"}
              >
                {status_line(:checking, @quote)}
              </span>
              <span class="k-fade" style={"animation-delay: #{@verdict_at}ms"}>{@status_line}</span>
            </span>
            <.link
              :if={@phase == :done and @verdict}
              id="next"
              class="btn btn-primary k-rise"
              navigate={~p"/quotes/#{@quote.quote_id}"}
              style={delayed("", @live?, @verdict_at)}
            >
              {if @verdict.kind == :priced, do: "Open quote", else: next_label(@quote)}<Icons.arrow />
            </.link>
          </div>
        </div>

        <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 440px minmax(0, 1fr) 392px; gap: 16px">
          <section
            class="k-card"
            style="display: flex; flex-direction: column; gap: 14px; padding: 18px 20px; min-height: 0"
            aria-label="The customer's words"
          >
            <.form for={@form} id="inquiry-form" phx-submit="receive" style="display: contents">
              <div style="display: flex; align-items: center; justify-content: space-between">
                <h2 class="k-h3">The customer's words</h2>
                <div class="k-seg" role="group" aria-label="Channel">
                  <button
                    :for={{key, label} <- [{"email", "Email"}, {"whatsapp", "WhatsApp"}]}
                    type="button"
                    id={"channel-#{key}"}
                    aria-pressed={to_string(@channel == key)}
                    phx-click="channel"
                    phx-value-channel={key}
                    disabled={@quote != nil}
                  >
                    {label}
                  </button>
                </div>
              </div>
              <div>
                <label class="k-label" for="inq-customer">From</label>
                <input
                  class="input"
                  id="inq-customer"
                  name="inquiry[customer_name]"
                  value={if @quote, do: @quote.customer_name, else: @form[:customer_name].value}
                  readonly={@quote != nil}
                  autocomplete="off"
                />
              </div>
              <%= if @quote do %>
                <%!-- The text keeps its own line breaks: no whitespace of the template may enter it. --%>
                <div
                  class="k-well"
                  id="inq-text"
                  aria-label="The inquiry, as the customer wrote it"
                  style="flex: 1; min-height: 0; padding: 14px 16px; font-size: 14px; line-height: 1.7; color: var(--text-primary); white-space: pre-wrap; overflow: hidden"
                  phx-no-format
                ><span :for={s <- @segments} id={s.fields != [] && "src-#{@key}-#{s.i}"} data-field={s.fields != [] && Enum.join(s.fields, " ")} class={s.fields != [] && ["k-src is-read", @live? && "is-lit"]} style={s.fields != [] && delayed("", @live?, s.at)}>{s.text}</span></div>
              <% else %>
                <textarea
                  class="k-well"
                  id="inq-text"
                  name="inquiry[raw_text]"
                  aria-label="The inquiry, as the customer wrote it"
                  placeholder="Paste the email or the WhatsApp message, as the customer wrote it"
                  style="flex: 1; min-height: 0; padding: 14px 16px; font-size: 14px; line-height: 1.7; color: var(--text-primary); resize: none; outline: none"
                >{@form[:raw_text].value}</textarea>
              <% end %>
              <div style="display: flex; align-items: center; justify-content: flex-end; gap: 12px; min-height: 30px">
                <p
                  :if={@error}
                  id="receive-error"
                  style="flex: 1; font-size: 12px; color: var(--error-ink)"
                >
                  {@error}
                </p>
                <button :if={!@quote} class="btn btn-primary" type="submit" id="read-inquiry">
                  Read inquiry
                </button>
                <button
                  :if={@quote && @phase not in [:unavailable]}
                  class="btn btn-ghost btn-sm"
                  type="button"
                  phx-click="replay"
                  id="replay"
                >
                  <Icons.again />Replay
                </button>
              </div>
            </.form>
          </section>

          <section
            class="k-card"
            style="display: flex; flex-direction: column; padding: 18px 20px; min-height: 0"
            aria-label="Read by the reading assistant"
            id="read"
          >
            <div style="display: flex; align-items: center; justify-content: space-between; padding-bottom: 14px">
              <h2 class="k-h3">Read by the assistant</h2>
              <span :if={@phase == :unavailable} class="badge badge-error">Unavailable</span>
            </div>
            <%= if @phase == :unavailable do %>
              <div
                class="k-well k-rise"
                style="display: flex; flex-direction: column; gap: 12px; padding: 18px 20px"
                id="unavailable"
              >
                <p class="k-h3">Nothing was read</p>
                <p class="eh-caption" style="font-size: 13px">
                  The reader was unavailable when this arrived, at {Format.time(@quote.received_at)}. Fill the line from the message; the rules check it as you go.
                </p>
                <.link
                  :if={@person.estimator?}
                  class="btn btn-primary"
                  navigate={~p"/quotes/#{@quote.quote_id}"}
                  style="align-self: flex-start"
                  id="by-hand"
                >
                  Fill the line by hand
                </.link>
              </div>
            <% else %>
              <div style="display: grid; grid-template-columns: 112px minmax(0, 1fr) 64px; gap: 12px; padding: 0 8px 8px; border-bottom: 1px solid var(--border-soft)">
                <span class="eh-eyebrow" style="font-size: 10px">Field</span>
                <span class="eh-eyebrow" style="font-size: 10px">Value</span>
                <span class="eh-eyebrow" style="font-size: 10px; text-align: right">How sure</span>
              </div>
              <ul style="display: flex; flex-direction: column" id="fields">
                <li
                  :for={{f, i} <- Enum.with_index(@fields)}
                  id={"field-#{@key}-#{f.key}"}
                  data-field={f.value not in [nil, :waiting] && f.key}
                  style="display: grid; grid-template-columns: 112px minmax(0, 1fr) 64px; gap: 12px; align-items: center; min-height: 44px; padding: 0 8px; border-bottom: 1px solid var(--border-faint); border-radius: 6px; transition: background-color var(--dur-hover) var(--ease)"
                >
                  <span style="font-size: 13px; color: var(--text-secondary)">{f.label}</span>
                  <%= cond do %>
                    <% f.value == :waiting -> %>
                      <span class="k-empty-val" style="width: 64px"></span>
                      <span></span>
                    <% f.value == nil -> %>
                      <.landing live?={@live?} at={field_at(i)}>
                        <span
                          class="k-empty-val k-fade"
                          style={delayed("justify-self: start", @live?, field_at(i))}
                        >
                          {f.absent}
                        </span>
                      </.landing>
                      <span></span>
                    <% true -> %>
                      <.landing live?={@live?} at={field_at(i)}>
                        <span
                          class={["k-rise", f.mono? && "k-mono"]}
                          style={
                            delayed(
                              "font-size: 14px; color: var(--text-primary)",
                              @live?,
                              field_at(i)
                            )
                          }
                        >
                          {f.value}
                        </span>
                      </.landing>
                      <span
                        class="k-mono k-fade"
                        style={
                          delayed(
                            "font-size: 12px; color: var(--text-tertiary); text-align: right",
                            @live?,
                            field_at(i)
                          )
                        }
                      >
                        {f.conf && "#{f.conf}%"}
                      </span>
                  <% end %>
                </li>
              </ul>
            <% end %>
          </section>

          <section
            class="k-card"
            style="display: flex; flex-direction: column; padding: 18px 20px; min-height: 0"
            aria-label="Checked by the catalogue's rules"
            id="rules"
          >
            <h2
              class="k-h3"
              style="padding-bottom: 12px; border-bottom: 1px solid var(--border-soft)"
              title={"Catalogue #{KestrowSalesWeb.Catalogue.terms().version}"}
            >
              Checked by the rules
            </h2>
            <p :if={@rules == []} class="eh-caption" style="padding: 16px 0; font-size: 13px">
              {if @phase == :unavailable,
                do: "Waits for the line, filled by hand.",
                else: "Waits for the reading."}
            </p>
            <div style="position: relative">
              <%!-- While the reveal plays, the caption holds the place of the first rule. --%>
              <p
                :if={@live? and @rules != []}
                class="eh-caption k-until"
                id={"rules-wait-#{@key}"}
                style={"position: absolute; inset: 0 0 auto 0; padding: 16px 0; font-size: 13px; animation-delay: #{@first_rule}ms"}
              >
                Waits for the reading.
              </p>
              <ul style="display: flex; flex-direction: column">
                <li
                  :for={{r, j} <- Enum.with_index(@rules)}
                  id={"rule-#{@key}-#{j}"}
                  class="k-rise"
                  title={"#{r.kind} · #{r.id}"}
                  style={
                    delayed(
                      "display: grid; grid-template-columns: 18px minmax(0, 1fr); gap: 10px; padding: 10px 0; border-bottom: 1px solid var(--border-faint)",
                      @live?,
                      rule_at(@first_rule, j)
                    )
                  }
                >
                  <svg
                    width="16"
                    height="16"
                    viewBox="0 0 16 16"
                    fill="none"
                    aria-hidden="true"
                    style={"margin-top: 1px; #{r.style}"}
                    stroke-width="1.6"
                  >
                    <circle cx="8" cy="8" r="6.5" style="stroke: var(--border-soft)"></circle>
                    <path d={r.icon}></path>
                  </svg>
                  <div style="display: flex; flex-direction: column; gap: 3px; min-width: 0">
                    <p style="font-size: 13px; line-height: 1.4; color: var(--text-primary)">
                      {r.text}
                    </p>
                    <p
                      :if={r.adds}
                      class="k-mono"
                      style="font-size: 11px; line-height: 1.4; color: var(--accent-ink)"
                    >
                      {r.adds}
                    </p>
                  </div>
                </li>
              </ul>
            </div>
            <div style="flex: 1"></div>
            <div
              :if={@verdict && @verdict.kind == :priced}
              class="k-well k-rise"
              id={"verdict-#{@key}"}
              style={
                delayed(
                  "display: flex; flex-direction: column; gap: 4px; padding: 14px 16px; border-color: var(--accent-border); background: var(--accent-soft)",
                  @live?,
                  @verdict_at
                )
              }
            >
              <p class="k-h3">{@verdict.title}</p>
              <div style="display: flex; align-items: baseline; justify-content: space-between">
                <span style="font-size: 24px; font-weight: 500; letter-spacing: -0.02em; color: var(--text-primary)">
                  {@verdict.price}
                </span>
                <span class="eh-caption" style="font-size: 12px">{@verdict.note}</span>
              </div>
            </div>
            <div
              :if={@verdict && @verdict.kind == :referred}
              class="k-well k-rise"
              id={"verdict-#{@key}"}
              style={
                delayed(
                  "display: flex; flex-direction: column; gap: 4px; padding: 14px 16px",
                  @live?,
                  @verdict_at
                )
              }
            >
              <p class="k-h3">{@verdict.title}</p>
              <span class="eh-caption" style="font-size: 12px">{@verdict.note}</span>
            </div>
          </section>
        </div>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".HoverLink">
          // Each field and the words it was read from light each other while either is hovered.
          export default {
            mounted() {
              const lit = (field, on) => {
                if (!field) return
                for (const name of field.split(" ")) {
                  this.el.querySelectorAll(`[data-field~="${name}"]`).forEach((el) => {
                    el.classList.toggle(el.tagName === "LI" ? "k-row-hover" : "is-hover", on)
                  })
                }
              }
              this.el.addEventListener("mouseover", (e) => {
                const el = e.target.closest("[data-field]")
                if (el) lit(el.dataset.field, true)
              })
              this.el.addEventListener("mouseout", (e) => {
                const el = e.target.closest("[data-field]")
                if (el) lit(el.dataset.field, false)
              })
            }
          }
        </script>
      </main>
    </Layouts.shell>
    """
  end

  # A value of the reveal: until it lands, the dashed placeholder holds its place.
  attr :live?, :boolean, required: true
  attr :at, :integer, required: true
  slot :inner_block, required: true

  defp landing(%{live?: false} = assigns), do: ~H"{render_slot(@inner_block)}"

  defp landing(assigns) do
    ~H"""
    <span class="k-stack">
      <span class="k-empty-val k-until" style={"width: 64px; animation-delay: #{@at}ms"}></span>
      {render_slot(@inner_block)}
    </span>
    """
  end

  defp field_at(i), do: @lead + i * @per_field
  defp rule_at(first, j), do: first + j * @per_rule

  defp delayed(style, false, _ms), do: style
  defp delayed("", true, ms), do: "animation-delay: #{ms}ms"
  defp delayed(style, true, ms), do: "#{style}; animation-delay: #{ms}ms"

  # The message's words, each source timed to light as its field's row lands.
  defp segments(nil), do: []

  defp segments(quote) do
    line = List.first(quote.lines)
    fields = (line && line.fields) || []
    order = Enum.map(InquiryView.fields(quote), & &1.key)

    quote.raw_text
    |> Words.segments(fields, KestrowSalesWeb.Catalogue.terms().min_confidence)
    |> Enum.with_index()
    |> Enum.map(fn {segment, i} ->
      row =
        segment.fields
        |> Enum.map(&Enum.find_index(order, fn key -> key == &1 end))
        |> Enum.reject(&is_nil/1)
        |> Enum.min(fn -> 0 end)

      Map.merge(segment, %{i: i, at: field_at(row)})
    end)
  end

  defp status_line(:idle, _quote), do: "Not received yet"
  defp status_line(:reading, quote), do: "Received #{Format.time(quote.received_at)} · reading"
  defp status_line(:checking, _quote), do: "Read · checking"

  defp status_line(:unavailable, quote),
    do: "Received #{Format.time(quote.received_at)} · the reader was unavailable"

  defp status_line(:done, %{read_by: :estimator} = quote),
    do: "Received #{Format.time(quote.received_at)} · filled by hand"

  defp status_line(:done, %{read_at: %DateTime{} = read} = quote),
    do:
      "Received #{Format.time(quote.received_at)} · read and checked in #{max(DateTime.diff(read, quote.received_at), 1)} s"

  defp status_line(:done, quote),
    do: "Received #{Format.time(quote.received_at)} · read and checked"

  defp next_label(%{route: :engineer}), do: "Open the engineer review"
  defp next_label(_quote), do: "Open the estimator task"
end
