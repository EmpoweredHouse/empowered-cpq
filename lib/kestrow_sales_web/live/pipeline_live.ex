defmodule KestrowSalesWeb.PipelineLive do
  @moduledoc """
  The pipeline, the home page: every quote by where it stands, its promise's clock, and the
  route filter (`?route=auto|estimator|engineer`). No command is issued here; each card opens
  its quote at its stage. It reads the pipeline again every few seconds, so a quote that moves
  on elsewhere moves here, and field service's stage of each order handed over once.
  """
  use KestrowSalesWeb, :live_view

  alias KestrowSales.Clock
  alias KestrowSales.Quoting
  alias KestrowSalesWeb.{Format, Pipeline}

  @every 2_000

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Process.send_after(self(), :tick, @every)

    {:ok,
     socket
     |> assign(page_title: "Pipeline", quotes: [], moved: MapSet.new(), stages: %{})
     |> read()}
  end

  @impl true
  def handle_params(params, _uri, socket),
    do: {:noreply, assign(socket, :route, Pipeline.route(params["route"]))}

  @impl true
  def handle_info(:tick, socket) do
    Process.send_after(self(), :tick, @every)
    {:noreply, read(socket)}
  end

  @impl true
  def handle_async({:stage, quote_id}, {:ok, {:ok, %{stage: stage}}}, socket),
    do: {:noreply, update(socket, :stages, &Map.put(&1, quote_id, stage_label(stage)))}

  def handle_async({:stage, _quote_id}, _failed, socket), do: {:noreply, socket}

  defp read(socket) do
    now = Clock.current().now()

    case Quoting.pipeline(socket.assigns.actor) do
      {:ok, quotes} ->
        socket
        |> assign(:moved, moved(socket.assigns.quotes, quotes, now))
        |> assign(quotes: quotes, now: now)
        |> read_stages(quotes)

      {:error, _reason} ->
        socket |> assign(:now, now) |> put_flash(:error, "The pipeline could not be read")
    end
  end

  # A quote whose stage changed since the last read, or lately when the board is first drawn: its
  # card rises in its new column, washed.
  defp moved([], quotes, now), do: Pipeline.moved_lately(quotes, now)

  defp moved(before, quotes, _now) do
    was = Map.new(before, &{&1.quote_id, &1.status})

    for q <- quotes,
        Map.get(was, q.quote_id, q.status) != q.status,
        into: MapSet.new(),
        do: q.quote_id
  end

  # Field service's stage of each order handed over, read once as the person signed in.
  defp read_stages(socket, quotes) do
    if connected?(socket) do
      unread =
        for %{status: :handed_over, quote_id: id} <- quotes,
            not Map.has_key?(socket.assigns.stages, id),
            do: id

      Enum.reduce(unread, socket, &ask_stage(&2, &1))
    else
      socket
    end
  end

  defp ask_stage(socket, id) do
    %{actor: actor, ehos_session: session} = socket.assigns

    socket
    |> assign(:stages, Map.put(socket.assigns.stages, id, "Handed over"))
    |> start_async({:stage, id}, fn -> Quoting.order_status(actor, session, id) end)
  end

  defp stage_label(stage) when is_binary(stage),
    do: stage |> String.replace("_", " ") |> String.capitalize()

  defp stage_label(_stage), do: "Handed over"

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(
        :columns,
        Pipeline.columns(
          assigns.quotes,
          assigns.now,
          assigns.route,
          assigns.moved,
          assigns.stages
        )
      )
      |> assign(:routes, Pipeline.routes(assigns.quotes, assigns.now))
      |> assign(:promises, Pipeline.promises(assigns.quotes, assigns.now))
      |> assign(:count, Pipeline.count(assigns.quotes, assigns.now))
      |> assign(:value, Pipeline.open_value(assigns.quotes))

    ~H"""
    <Layouts.shell flash={@flash} person={@person} now={@now} nav={:pipeline}>
      <main
        class="k-page"
        style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 24px 32px 16px"
      >
        <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
          <div style="display: flex; align-items: baseline; gap: 16px">
            <h1 class="k-title">Quotes</h1>
            <p :if={@count > 0} class="eh-caption" id="pipeline-summary">
              {@count} quotes · <span class="k-mono k-ink-2">{Format.money(@value)}</span>
              priced or sent
            </p>
          </div>
          <div class="k-seg" role="group" aria-label="Filter by route">
            <.link
              :for={r <- @routes}
              id={"route-#{r.key}"}
              patch={if r.key == :all, do: ~p"/", else: ~p"/?route=#{r.key}"}
              class="k-seg-btn"
              aria-pressed={to_string(@route == r.key)}
            >
              {r.label}<span class="k-count">{r.count}</span>
            </.link>
          </div>
        </div>

        <%= if @count == 0 do %>
          <div
            id="pipeline-empty"
            class="k-rise"
            style="display: flex; align-items: center; gap: 16px; padding: 24px 0"
          >
            <p class="k-h3">No inquiries yet</p>
            <.link :if={@person.estimator?} class="btn btn-primary" navigate={~p"/inquiries/new"}>
              New inquiry
            </.link>
          </div>
        <% else %>
          <div class="k-promises k-rise" aria-label="Promises" id="promises">
            <p class="k-promise" id="promise-four-hours">
              <b>4-hour promise</b><span>{@promises.running} running</span><span :if={@promises.next}>next due <span class="k-mono k-ink">{@promises.next.at}</span>,
              <span class="k-mono">{@promises.next.ref}</span></span><span
                :if={@promises.broken != []}
                class="k-error"
              >{length(@promises.broken)} broken,
              <span class="k-mono">{Enum.join(@promises.broken, ", ")}</span></span>
            </p>
            <span class="k-vline"></span>
            <p class="k-promise" id="promise-fourteen-days">
              <b>14-day promise</b><span>{@promises.awaiting} awaiting an answer</span><span :if={
                @promises.next_answer
              }>next due <span class="k-mono k-ink">{@promises.next_answer.at}</span>,
              <span class="k-mono">{@promises.next_answer.ref}</span></span>
            </p>
          </div>

          <div
            id="board"
            style="flex: 1; min-height: 0; display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); gap: 12px"
          >
            <section
              :for={col <- @columns}
              id={"column-#{col.status}"}
              style="display: flex; flex-direction: column; gap: 10px; min-width: 0"
              aria-label={col.label}
            >
              <div class="k-col-head">
                <h2 class="k-h3" style="font-size: 13px">{col.label}</h2>
                <span class="k-count">{length(col.items)}</span>
              </div>
              <div style="display: flex; flex-direction: column; gap: 8px">
                <.link
                  :for={q <- col.items}
                  id={"card-#{@route}-#{q.status}-#{q.id}"}
                  navigate={card_path(q)}
                  class={["k-qcard", if(q.moved?, do: "k-moved", else: "k-rise")]}
                  title={q.title}
                  style={"--i: #{q.i}"}
                  phx-remove={JS.transition("k-leave-fade", time: 200)}
                >
                  <span style="display: flex; align-items: center; justify-content: space-between; gap: 6px">
                    <span class="k-ref">{q.ref}</span>
                    <span
                      :if={q.route}
                      class={["badge", q.route == :auto && "badge-success"]}
                      style="padding: 3px 6px; font-size: 9px"
                    >
                      {route_label(q.route)}
                    </span>
                  </span>
                  <span class="k-qcard-cust">{q.cust}</span>
                  <span :if={match?({:value, _}, q.line)} class="k-qcard-value">{elem(q.line, 1)}</span>
                  <span :if={match?({:note, _}, q.line)} class="k-qcard-note">{elem(q.line, 1)}</span>
                  <span class="k-qcard-foot">
                    <span class="k-qcard-meta">{q.meta}</span>
                    <span class={["k-qcard-clock", q.clock.text_cls]}>{q.clock.label}</span>
                  </span>
                  <span class={["k-qcard-edge", q.clock.cls]}><i style={"width: #{q.clock.pct}%"}></i></span>
                </.link>
                <p :if={col.items == []} class="eh-caption" style="padding: 12px 2px; font-size: 12px">
                  {if @route == :all, do: "None right now", else: "None on this route"}
                </p>
              </div>
            </section>
          </div>
        <% end %>
      </main>
    </Layouts.shell>
    """
  end

  defp card_path(%{status: status, id: id}) when status in [:received, :read],
    do: ~p"/inquiries/#{id}"

  defp card_path(%{status: status, id: id}) when status in [:sent, :accepted, :handed_over],
    do: ~p"/quotes/#{id}/send"

  defp card_path(%{id: id}), do: ~p"/quotes/#{id}"

  defp route_label(:auto), do: "Auto"
  defp route_label(:estimator), do: "Estimator"
  defp route_label(:engineer), do: "Engineer"
end
