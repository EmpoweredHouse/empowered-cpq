defmodule KestrowSalesWeb.EstimatorComponents do
  @moduledoc """
  Screen 4 of the Sales design, the estimator's task: the customer's words, the site and dates,
  the line field by field with each reason the rules give, and the questions to ask the
  customer. Every change is checked by the same rules at once, recording nothing
  (`KestrowSales.Quoting.preview_line/3`), and the footer says what saving would do.

  `KestrowSalesWeb.QuoteLive` holds the task's state under `:task` and hands this module the
  task's events.
  """
  use KestrowSalesWeb, :html

  import KestrowSalesWeb.QuoteComponents, only: [crumbs: 1, promise_pill: 1, site_form: 1]

  alias KestrowSales.Quoting
  alias KestrowSalesWeb.{Catalogue, Format, Icons, QuoteComponents, QuoteView, Refusal}
  alias KestrowSalesWeb.{SignedIn, Words}

  @labels %{
    "quantity" => "Quantity",
    "fire_rating" => "Fire rating",
    "leaves" => "Leaves",
    "width_mm" => "Width, mm",
    "height_mm" => "Height, mm",
    "glazing" => "Glazing",
    "hardware" => "Hardware"
  }
  @not_given ~w(fire_rating leaves)
  @kinds %{
    missing: {"Missing", "badge-outline"},
    uncertain: {"Uncertain", ""},
    incompatible: {"Incompatible", "badge-error"},
    non_standard: {"Non-standard", ""}
  }

  @doc "The task's state for the quote just opened: its line as it stands, nothing changed."
  @spec opened(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  def opened(socket) do
    quote = socket.assigns.quote

    socket
    |> assign(:task, task(quote))
    |> assign(:site_form, QuoteComponents.site_values(quote) |> to_form(as: :site))
  end

  defp task(quote) do
    line = line(quote)
    shown = shown(line)

    %{
      line_id: line && line.line_id,
      shown: shown,
      values: shown,
      confirmed: MapSet.new(),
      evaluation: line && line.evaluation,
      off: MapSet.new(),
      saved: nil,
      error: nil
    }
  end

  defp line(%{lines: lines}),
    do: Enum.find(lines, &(&1.progress == :with_estimator)) || List.first(lines)

  defp attributes, do: ["quantity" | Enum.map(Catalogue.attributes(), & &1.id)]

  # What each field shows: the value given or read, else the catalogue's default.
  # A line nothing read starts from the catalogue's defaults, as a line read without them would.
  defp shown(nil) do
    Map.new(attributes(), fn attribute ->
      {attribute, (Catalogue.attribute(attribute) || %{})[:default] || ""}
    end)
  end

  defp shown(line) do
    Map.new(attributes(), fn attribute ->
      given = Enum.find_value(line.fields, &(&1.attribute == attribute && &1.value))
      {attribute, given || default(line, attribute) || ""}
    end)
  end

  defp default(line, attribute) do
    Enum.find_value(
      line.evaluation.configuration,
      &((&1.attribute == attribute and &1.origin == :default) && &1.value)
    )
  end

  @doc false
  def handle_event("preview", %{"fields" => fields}, socket) do
    task = %{
      socket.assigns.task
      | values: Map.merge(socket.assigns.task.values, fields),
        saved: nil
    }

    {:noreply, socket |> assign(:task, task) |> preview()}
  end

  def handle_event("confirm_field", %{"attribute" => attribute}, socket) do
    task = socket.assigns.task

    {:noreply,
     socket
     |> assign(:task, %{task | confirmed: MapSet.put(task.confirmed, attribute)})
     |> preview()}
  end

  def handle_event("undo", _params, socket),
    do: {:noreply, assign(socket, :task, task(socket.assigns.quote))}

  def handle_event("save", _params, socket) do
    task = socket.assigns.task

    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, _receipt} <- save(actor, socket.assigns.quote_id, task) do
      socket = KestrowSalesWeb.QuoteLive.reread(socket)
      fresh = task(socket.assigns.quote)
      saved = if task.line_id, do: saved(task.evaluation), else: saved(fresh.evaluation)
      {:noreply, assign(socket, :task, %{fresh | saved: saved, off: task.off})}
    else
      {:error, reason} ->
        {:noreply, assign(socket, :task, %{task | error: Refusal.message(reason)})}
    end
  end

  def handle_event("toggle_question", %{"attribute" => attribute}, socket) do
    task = socket.assigns.task

    off =
      if MapSet.member?(task.off, attribute),
        do: MapSet.delete(task.off, attribute),
        else: MapSet.put(task.off, attribute)

    {:noreply, assign(socket, :task, %{task | off: off})}
  end

  def handle_event("ask", _params, socket) do
    task = socket.assigns.task
    questions = for q <- questions(task), q.on, do: q.text

    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, _receipt} <-
           Quoting.request_information(actor, socket.assigns.quote_id, %{"questions" => questions}) do
      {:noreply,
       socket |> KestrowSalesWeb.QuoteLive.reread() |> assign(:task, %{task | error: nil})}
    else
      {:error, reason} ->
        {:noreply, assign(socket, :task, %{task | error: Refusal.message(reason)})}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @doc false
  def handle_async(_name, _result, socket), do: {:noreply, socket}

  # Nothing was read yet, so there is no line to check: the reading by hand comes first.
  defp preview(%{assigns: %{task: %{line_id: nil}}} = socket), do: socket

  defp preview(socket) do
    %{quote: quote, task: task} = socket.assigns

    case Quoting.preview_line(quote, task.line_id, correction_form(task)) do
      {:ok, evaluation} -> assign(socket, :task, %{task | evaluation: evaluation, error: nil})
      {:error, reason} -> assign(socket, :task, %{task | error: Refusal.message(reason)})
    end
  end

  # A line nothing read is recorded as the estimator's reading of the inquiry; a line read is
  # corrected.
  defp save(actor, quote_id, %{line_id: nil} = task),
    do: Quoting.record_reading(actor, quote_id, reading_form(task))

  defp save(actor, quote_id, task),
    do:
      Quoting.correct_line(
        actor,
        quote_id,
        Map.put(correction_form(task), "line_id", task.line_id)
      )

  # The reading form, as `inquiry_read` reads it: one line, each field the estimator filled in,
  # certain since the estimator gives it.
  defp reading_form(task) do
    fields =
      for attribute <- attributes(), Map.get(task.values, attribute, "") != "" do
        %{
          "attribute" => attribute,
          "value" => Map.fetch!(task.values, attribute),
          "confidence" => "100",
          "given_by" => "estimator"
        }
      end

    rows = fn list -> list |> Enum.with_index() |> Map.new(fn {row, i} -> {"#{i}", row} end) end

    %{
      "lines" =>
        rows.([%{"line_id" => "line-1", "family" => "doorset", "fields" => rows.(fields)}])
    }
  end

  # The correction form, as `correct_line` reads it: its rows as `inputs_for` sends them.
  defp correction_form(task) do
    rows =
      task
      |> corrections()
      |> Enum.with_index()
      |> Map.new(fn {row, i} -> {Integer.to_string(i), row} end)

    %{"corrections" => rows}
  end

  # Only what the estimator changed, or confirmed as read: a blank clears a field.
  defp corrections(task) do
    for attribute <- attributes(),
        Map.get(task.values, attribute) != Map.get(task.shown, attribute) or
          MapSet.member?(task.confirmed, attribute),
        do: %{"attribute" => attribute, "value" => Map.get(task.values, attribute, "")}
  end

  defp saved(evaluation) do
    case route(evaluation) do
      :auto -> "Saved · priced at #{Format.money(evaluation.line_price)}"
      :engineer -> "Saved · sent to an engineer"
      :estimator -> "Saved · #{reasons_left(length(evaluation.reasons))}"
    end
  end

  defp route(%{reasons: []}), do: :auto

  defp route(%{reasons: reasons}) do
    if Enum.all?(reasons, &(&1.kind == :non_standard)), do: :engineer, else: :estimator
  end

  defp reasons_left(1), do: "1 reason left"
  defp reasons_left(n), do: "#{n} reasons left"

  defp questions(task) do
    ((task.evaluation && task.evaluation.reasons) || [])
    |> Enum.filter(&(&1.kind in [:missing, :uncertain]))
    |> Enum.uniq_by(&Catalogue.reason_attribute/1)
    |> Enum.map(fn reason ->
      attribute = Catalogue.reason_attribute(reason)

      %{
        attribute: attribute,
        text: reason.question || Catalogue.question(attribute),
        on: not MapSet.member?(task.off, attribute)
      }
    end)
  end

  @doc "The screen."
  attr :quote, :map, required: true
  attr :now, DateTime, required: true
  attr :person, :map, required: true
  attr :task, :map, required: true
  attr :site_form, :any, required: true
  attr :site_error, :string, default: nil

  def estimator_screen(assigns) do
    %{quote: quote, task: task} = assigns
    line = Enum.find(quote.lines, &(&1.line_id == task.line_id))
    evaluation = task.evaluation
    route = if evaluation, do: route(evaluation), else: :estimator
    asked? = quote.information_requested_at != nil
    questions = if asked?, do: asked(quote), else: questions(task)
    rows = rows(line, task)
    priced? = quote.status == :priced

    assigns =
      assign(assigns,
        rows: rows,
        changed: Enum.count(rows, & &1.changed?),
        corrections: length(corrections(task)),
        segments:
          Words.segments(
            quote.raw_text,
            (line && line.fields) || [],
            Catalogue.terms().min_confidence
          ),
        pill: QuoteView.four_hour_pill(quote, assigns.now),
        route: route,
        reasons: (evaluation && length(evaluation.reasons)) || 0,
        evaluation: evaluation,
        asked?: asked?,
        questions: questions,
        priced?: priced?,
        confirmed?: QuoteView.site_confirmed?(quote),
        contact: first_name(quote.contact_name),
        copy: copy_text(quote, questions, assigns.person),
        unread?: quote.lines == []
      )

    ~H"""
    <main
      class="k-page"
      id="estimator"
      style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 16px 32px 20px"
    >
      <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
        <div style="display: flex; flex-direction: column; gap: 4px; min-width: 0">
          <.crumbs quote={@quote} />
          <h1 class="k-title">{@quote.customer_name}</h1>
          <p class="eh-caption" style="display: flex; align-items: center; gap: 8px">
            <span class="badge">{if @priced?, do: "Priced", else: "With an estimator"}</span>
            <span class="k-ref">{@quote.reference}</span><span>·</span>
            <span>{QuoteView.site(@quote)}</span><span>·</span>
            <span>{QuoteView.from(@quote, @now)}</span>
          </p>
        </div>
        <.promise_pill id="four-hour-promise" label="4-hour promise" pill={@pill} />
      </div>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 330px minmax(0, 1fr) 360px; gap: 16px">
        <div style="display: flex; flex-direction: column; gap: 12px; min-height: 0">
          <section
            class="k-card"
            style="display: flex; flex-direction: column; gap: 12px; padding: 16px 18px"
            aria-label="The customer's words"
            id="words"
          >
            <h2 class="k-h3">The customer's words</h2>
            <%!-- The text keeps its own line breaks: no whitespace of the template may enter it. --%>
            <div
              class="k-well"
              style="padding: 12px 14px; font-size: 14px; line-height: 1.7; color: var(--text-primary); white-space: pre-wrap"
              phx-no-format
            ><span :for={s <- @segments} class={s.fields != [] && ["k-src", if(s.unsure?, do: "is-unsure", else: "is-read")]}>{s.text}</span></div>
            <p :if={@unread?} class="eh-caption" style="font-size: 12px">
              The reader was unavailable at {Format.time(@quote.received_at)}: nothing was read. Fill the line from the message.
            </p>
          </section>
          <section
            class="k-card"
            style="display: flex; flex-direction: column; gap: 10px; padding: 16px 18px"
            aria-label="Site and dates"
            id="site"
          >
            <div style="display: flex; justify-content: space-between; align-items: center">
              <h2 class="k-h3">Site and dates</h2>
              <span :if={@confirmed?} class="badge k-drop" id="site-confirmed">
                Confirmed{QuoteComponents.confirmed_at(@quote.site_confirmed_at, @now)}
              </span>
              <span :if={!@confirmed?} class="badge badge-outline">Not confirmed</span>
            </div>
            <.site_form
              form={@site_form}
              error={@site_error}
              estimator?={@person.estimator? and !@confirmed?}
              button="btn btn-sm"
              mono={false}
            />
          </section>
        </div>

        <section
          class="k-card"
          style="display: flex; flex-direction: column; padding: 16px 20px; align-self: start"
          aria-label="The line"
          id="line"
        >
          <h2 class="k-h3" style="padding-bottom: 12px">Settle each reason, or ask the customer</h2>
          <div style="display: grid; grid-template-columns: 104px 220px minmax(0, 1fr); gap: 14px; padding: 0 8px 8px; border-bottom: 1px solid var(--border-soft)">
            <span class="eh-eyebrow" style="font-size: 10px">Field</span>
            <span class="eh-eyebrow" style="font-size: 10px">Value</span>
            <span class="eh-eyebrow" style="font-size: 10px">Reason</span>
          </div>
          <.form for={%{}} as={:fields} id="line-form" phx-change="preview" phx-submit="save">
            <ul style="display: flex; flex-direction: column">
              <li
                :for={f <- @rows}
                id={"row-#{f.attribute}"}
                style="display: grid; grid-template-columns: 104px 220px minmax(0, 1fr); gap: 14px; align-items: center; min-height: 54px; padding: 0 8px; border-bottom: 1px solid var(--border-faint)"
              >
                <label
                  for={"field-#{f.attribute}"}
                  style="font-size: 13px; color: var(--text-secondary)"
                >
                  {f.label}
                </label>
                <span :if={f.options} class="k-select">
                  <select
                    class={["select input-sm", f.changed? && "k-field-changed"]}
                    id={"field-#{f.attribute}"}
                    name={"fields[#{f.attribute}]"}
                    disabled={!@person.estimator? or @priced?}
                  >
                    <option :for={{v, t} <- f.options} value={v} selected={v == f.value}>{t}</option>
                  </select>
                  <Icons.chevron />
                </span>
                <input
                  :if={!f.options}
                  class={["input input-sm k-mono", f.changed? && "k-field-changed"]}
                  id={"field-#{f.attribute}"}
                  name={"fields[#{f.attribute}]"}
                  type="number"
                  inputmode="numeric"
                  placeholder="Not given"
                  value={f.value}
                  phx-debounce="250"
                  disabled={!@person.estimator? or @priced?}
                />
                <span
                  style="display: flex; align-items: center; gap: 8px; min-width: 0"
                  title={f.title}
                >
                  <%= if f.reason do %>
                    <span class={["badge k-rise", elem(f.reason, 1)]}>{elem(f.reason, 0)}</span>
                    <span
                      class="k-rise"
                      style="font-size: 12px; color: var(--text-secondary); white-space: nowrap; overflow: hidden; text-overflow: ellipsis"
                    >
                      {f.short}
                    </span>
                    <button
                      :if={f.can_confirm? and @person.estimator?}
                      id={"confirm-#{f.attribute}"}
                      class="btn btn-ghost btn-sm"
                      type="button"
                      phx-click="confirm_field"
                      phx-value-attribute={f.attribute}
                      title="Keep the value as read, as yours"
                      style="height: 24px; padding: 0 8px"
                    >
                      Confirm
                    </button>
                  <% else %>
                    <Icons.tick class="k-rise" />
                    <span
                      class="k-rise"
                      style="font-size: 12px; color: var(--text-tertiary); white-space: nowrap; overflow: hidden; text-overflow: ellipsis"
                    >
                      {f.origin}
                    </span>
                  <% end %>
                </span>
              </li>
            </ul>
            <div style="display: flex; align-items: center; justify-content: space-between; gap: 12px; margin-top: 16px; padding-top: 14px; border-top: 1px solid var(--border-soft)">
              <div style="display: flex; flex-direction: column; gap: 2px; min-width: 0" id="summary">
                <p
                  class={if @route == :auto, do: "k-accent", else: "k-ink"}
                  style="font-size: 14px; font-weight: 500"
                >
                  {if @unread?, do: "Nothing read yet", else: summary(@route, @reasons, @evaluation)}
                </p>
                <span :if={@task.saved} class="eh-caption k-rise" style="font-size: 12px">{@task.saved}</span>
                <span :if={!@task.saved} class="eh-caption" style="font-size: 12px">
                  {if @unread?,
                    do: "saving records the line as you filled it; the rules then check it",
                    else: sub_summary(@changed, @route, @evaluation)}
                </span>
                <span
                  :if={@task.error}
                  id="task-error"
                  class="k-rise"
                  style="font-size: 12px; color: var(--error-ink)"
                >
                  {@task.error}
                </span>
              </div>
              <span style="display: flex; gap: 8px; flex: none">
                <.link
                  :if={@priced?}
                  id="open-quote"
                  class="btn btn-primary k-rise"
                  navigate={~p"/quotes/#{@quote.quote_id}"}
                >
                  Open quote<Icons.arrow />
                </.link>
                <button
                  :if={!@priced? and @person.estimator?}
                  class="btn btn-ghost btn-sm"
                  type="button"
                  phx-click="undo"
                  id="undo"
                >
                  Undo changes
                </button>
                <button
                  :if={!@priced? and @person.estimator?}
                  class="btn btn-primary"
                  type="submit"
                  id="save"
                  disabled={@corrections == 0 or @task.saved != nil}
                >
                  Save corrections
                </button>
              </span>
            </div>
          </.form>
        </section>

        <section
          class="k-card"
          style="display: flex; flex-direction: column; gap: 10px; padding: 16px 18px; align-self: start"
          aria-label="Ask the customer"
          id="ask"
        >
          <div style="display: flex; justify-content: space-between; align-items: center">
            <h2 class="k-h3">Ask the customer</h2>
            <span :if={@asked?} class="badge k-drop" id="asked">
              Asked {Format.when_(@quote.information_requested_at, @now, with_time: true)}
            </span>
          </div>
          <ul style="display: flex; flex-direction: column; gap: 2px">
            <li
              :for={q <- @questions}
              id={"question-#{q.attribute}"}
              phx-remove={JS.transition("k-leave", time: 200)}
              class="k-rise"
              style="display: flex; gap: 10px; align-items: flex-start; padding: 5px 0"
            >
              <input
                type="checkbox"
                id={"q-#{q.attribute}"}
                checked={q.on}
                disabled={@asked? or !@person.estimator?}
                phx-click="toggle_question"
                phx-value-attribute={q.attribute}
                style="margin-top: 3px; accent-color: var(--lime-deep); width: 15px; height: 15px"
              />
              <label
                for={"q-#{q.attribute}"}
                style="font-size: 13px; line-height: 1.4; color: var(--text-primary)"
              >
                {q.text}
              </label>
            </li>
            <li
              :if={@questions == []}
              class="eh-caption k-fade"
              style="padding: 6px 0"
              id="nothing-to-ask"
            >
              Nothing left to ask.
            </li>
          </ul>
          <div
            :if={@questions != [] and !@asked? and @person.estimator?}
            style="display: flex; gap: 8px; align-items: center; margin-top: 4px"
          >
            <button
              class="btn btn-sm"
              type="button"
              id="copy-questions"
              phx-hook=".CopyQuestions"
              data-text={@copy}
            >
              <Icons.copy /><span data-label>Copy questions</span>
            </button>
            <button
              class="btn btn-sm"
              type="button"
              id="record-asked"
              phx-click="ask"
              disabled={Enum.all?(@questions, &(!&1.on))}
            >
              Record as asked
            </button>
          </div>
          <p
            :if={@asked? and @reasons > 0 and !@task.saved}
            class="eh-caption k-fade"
            style="font-size: 12px"
          >
            Waiting for {@contact}'s answer. Enter it in the fields and save.
          </p>
        </section>
      </div>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyQuestions">
        export default {
          mounted() {
            this.el.addEventListener("click", () => {
              const label = this.el.querySelector("[data-label]")
              try { navigator.clipboard && navigator.clipboard.writeText(this.el.dataset.text) } catch (_e) {}
              label.textContent = "Copied"
              clearTimeout(this.timer)
              this.timer = setTimeout(() => { label.textContent = "Copy questions" }, 1800)
            })
          }
        }
      </script>
    </main>
    """
  end

  defp rows(line, task) do
    evaluation = task.evaluation
    reasons = (evaluation && evaluation.reasons) || []
    configuration = (evaluation && evaluation.configuration) || []
    fields = (line && line.fields) || []

    for attribute <- attributes() do
      row(
        attribute,
        task,
        Enum.find(reasons, &(Catalogue.reason_attribute(&1) == attribute)),
        Enum.find(fields, &(&1.attribute == attribute)),
        Enum.find(configuration, &(&1.attribute == attribute))
      )
    end
  end

  defp row(attribute, task, reason, field, setting) do
    value = Map.get(task.values, attribute, "")
    confirmed? = MapSet.member?(task.confirmed, attribute)

    %{
      attribute: attribute,
      label: @labels[attribute] || attribute,
      value: value,
      options: options(attribute),
      changed?:
        value != Map.get(task.shown, attribute) or confirmed? or given_by_estimator?(field),
      reason: reason && @kinds[reason.kind],
      short: reason && short(reason, field),
      title: title(reason, setting, field),
      can_confirm?: uncertain?(reason) and value != "" and not confirmed?,
      origin: origin(setting)
    }
  end

  defp given_by_estimator?(%{given_by: :estimator}), do: true
  defp given_by_estimator?(_field), do: false

  defp uncertain?(%{kind: :uncertain}), do: true
  defp uncertain?(_reason), do: false

  defp title(nil, setting, field), do: origin_title(setting, field)
  defp title(reason, _setting, field), do: detail(reason, field)

  defp options("quantity"), do: nil

  defp options(attribute) do
    case Catalogue.attribute(attribute) do
      %{options: [_ | _] = options} ->
        given = Enum.map(options, &{&1.id, &1.label})
        if attribute in @not_given, do: [{"", "Not given"} | given], else: given

      _number ->
        nil
    end
  end

  defp short(%{kind: :uncertain}, %{confidence: c}), do: "#{c}%"
  defp short(%{kind: :missing}, _field), do: ""

  defp short(%{kind: :incompatible} = reason, _field) do
    if Catalogue.reason_attribute(reason) == "glazing",
      do: "standard glass in a fire door",
      else: range_detail(reason)
  end

  defp short(reason, _field), do: range_detail(reason)

  defp detail(%{kind: :uncertain}, %{confidence: c, source: source}), do: "#{c}% · “#{source}”"
  defp detail(%{kind: :missing}, _field), do: "not in the message"
  defp detail(reason, _field), do: range_detail(reason)

  defp range_detail(%{kind: kind, rule: rule}) do
    case Catalogue.rule(rule) do
      %{standard_max: std, engineering_max: eng} when is_integer(std) ->
        if kind == :non_standard,
          do: "#{rule} · standard to #{std}",
          else: "#{rule} · not made above #{eng}"

      _other ->
        rule || ""
    end
  end

  defp origin(%{origin: :default}), do: "Catalogue default"
  defp origin(%{origin: :rule}), do: "Set by a rule"
  defp origin(_setting), do: ""

  defp origin_title(%{origin: :rule, rule: rule}, _field), do: "Set by rule #{rule}"
  defp origin_title(%{origin: :default}, _field), do: "Catalogue default"
  defp origin_title(%{origin: :estimator}, _field), do: "Given by you, checked"
  defp origin_title(_setting, %{given_by: :estimator}), do: "Given by you, checked"
  defp origin_title(_setting, %{confidence: c}), do: "Read at #{c}%"
  defp origin_title(_setting, _field), do: ""

  defp summary(:auto, _n, evaluation),
    do: "No reasons left · #{Format.money(evaluation.line_price)}"

  defp summary(:engineer, _n, _evaluation), do: "Only non-standard left"
  defp summary(_route, n, _evaluation), do: reasons_left(n)

  defp sub_summary(changed, route, evaluation) do
    fields =
      case changed do
        0 -> ""
        1 -> "1 field changed, "
        n -> "#{n} fields changed, "
      end

    fields <>
      case route do
        :auto ->
          "saving prices it: #{evaluation.quantity} doorsets, #{evaluation.crew_hours} crew hours"

        :engineer ->
          "saving sends it to an engineer"

        _estimator ->
          "stays with an estimator"
      end
  end

  defp asked(quote) do
    quote.questions_asked
    |> Enum.with_index()
    |> Enum.map(fn {text, i} -> %{attribute: "asked-#{i}", text: text, on: true} end)
  end

  defp greeting(nil), do: "Hello,"
  defp greeting(name), do: "Hi #{first_name(name)},"

  defp first_name(nil), do: "the customer"
  defp first_name(name), do: name |> String.split(" ") |> List.first()

  defp copy_text(quote, questions, person) do
    chosen = for q <- questions, q.on, do: q.text

    lines =
      chosen
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {text, i} -> "#{i}. #{text}" end)

    "#{greeting(quote.contact_name)} to price the doors we need to know:\n#{lines}\n" <>
      "Thanks, #{first_name(person.name)}, Kestrow & Sons"
  end
end
