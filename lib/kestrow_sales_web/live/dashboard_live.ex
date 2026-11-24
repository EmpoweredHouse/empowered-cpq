defmodule KestrowSalesWeb.DashboardLive do
  @moduledoc """
  The dashboard, "How quoting is going": the four-hour promise over twelve weeks, three tiles,
  the inquiries a week and who priced them, the hours to a price or a question, why a person was
  needed and where the inquiries went; or the same figures as a table. Every figure is the log's
  (`KestrowSalesWeb.Dashboard`).

  The twelve weeks end with this week unless the URL's `to` names an earlier one, so a reload
  keeps them; "‹" and "›" move them four weeks, and "This week" brings them back.

  Hovering a week lights it in both charts and shows its figures; it is drawn in the browser
  (a colocated hook), since it changes nothing the server holds.
  """
  use KestrowSalesWeb, :live_view

  alias KestrowSales.{Clock, Quoting}
  alias KestrowSalesWeb.{Dashboard, Format}

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, assign(socket, page_title: "Dashboard", view: :charts)}

  @impl true
  def handle_params(params, _uri, socket) do
    now = Clock.current().now()
    actor = socket.assigns.actor
    window = Dashboard.window(params["to"], now)
    socket = assign(socket, now: now, window: window)

    with {:ok, weeks} <- Quoting.weeks(actor, window.from),
         {:ok, quotes} <- Quoting.pipeline(actor, nil, before: Dashboard.until(window)) do
      {:noreply, assign(socket, :d, Dashboard.build(weeks, quotes, now, window))}
    else
      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:d, Dashboard.build([], [], now, window))
         |> put_flash(:error, "The dashboard could not be read")}
    end
  end

  @impl true
  def handle_event("view", %{"view" => view}, socket) when view in ~w(charts table),
    do: {:noreply, assign(socket, :view, String.to_existing_atom(view))}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.shell flash={@flash} person={@person} now={@now} nav={:dashboard}>
      <main
        class="k-page"
        id="dashboard"
        style="position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 16px; padding: 24px 32px 20px"
      >
        <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
          <div style="display: flex; align-items: baseline; gap: 16px">
            <h1 class="k-title">How quoting is going</h1>
            <p class="eh-caption" id="dashboard-caption">12 weeks to {Format.day(@d.ends)}</p>
          </div>
          <div style="display: flex; align-items: center; gap: 12px">
            <div class="k-seg" role="group" aria-label="Weeks">
              <button
                type="button"
                id="weeks-back"
                aria-label="Four weeks back"
                disabled={is_nil(@window.back)}
                phx-click={@window.back && JS.patch(weeks_path(@window.back, @window))}
              >
                ‹
              </button>
              <button
                type="button"
                id="weeks-this"
                aria-pressed={to_string(@d.this_week?)}
                phx-click={JS.patch(~p"/dashboard")}
              >
                This week
              </button>
              <button
                type="button"
                id="weeks-forward"
                aria-label="Four weeks forward"
                disabled={is_nil(@window.forward)}
                phx-click={@window.forward && JS.patch(weeks_path(@window.forward, @window))}
              >
                ›
              </button>
            </div>
            <div class="k-seg" role="group" aria-label="View">
              <button
                type="button"
                id="view-charts"
                aria-pressed={to_string(@view == :charts)}
                phx-click="view"
                phx-value-view="charts"
              >
                Charts
              </button>
              <button
                type="button"
                id="view-table"
                aria-pressed={to_string(@view == :table)}
                phx-click="view"
                phx-value-view="table"
              >
                Table
              </button>
            </div>
          </div>
        </div>

        <div style="display: grid; grid-template-columns: 400px repeat(3, minmax(0, 1fr)); gap: 12px; height: 118px">
          <section
            class="k-card"
            id="hero"
            style="display: flex; flex-direction: column; justify-content: space-between; padding: 14px 18px; border-color: var(--accent-border)"
            aria-label="Priced or asked within 4 hours"
          >
            <p class="eh-eyebrow" style="font-size: 10px">Priced or asked within 4 hours</p>
            <div style="display: flex; align-items: baseline; gap: 12px">
              <span
                class="k-drop"
                style="font-size: 52px; font-weight: 500; letter-spacing: -0.035em; line-height: 0.95; color: var(--text-primary)"
              >
                {@d.hero}
              </span>
              <span style="font-size: 12px; line-height: 1.35; color: var(--text-secondary)">
                {@d.kept} of {@d.received - @d.suspended - @d.due} kept<br />{@d.broken} broken · {@d.suspended} suspended{if @d.due >
                                                                                                                                0,
                                                                                                                              do:
                                                                                                                                " · #{@d.due} due"}
              </span>
            </div>
            <span style="display: flex; gap: 2px; height: 6px" aria-hidden="true">
              <span
                class="k-grow"
                style={"flex: #{@d.kept}; border-radius: 3px 0 0 3px; background: var(--accent-mark)"}
              ></span>
              <span
                class="k-grow"
                style={"flex: #{@d.broken}; border-radius: 0 3px 3px 0; background: var(--error-ink); --i: 3"}
              ></span>
            </span>
          </section>
          <section
            :for={{t, i} <- Enum.with_index(@d.tiles, 1)}
            class="k-card k-rise"
            id={"tile-#{i}"}
            style={"--i: #{i}; display: flex; flex-direction: column; justify-content: space-between; padding: 14px 16px"}
            aria-label={t.label}
          >
            <p class="eh-eyebrow" style="font-size: 10px">{t.label}</p>
            <p style="font-size: 26px; font-weight: 500; letter-spacing: -0.02em; line-height: 1; color: var(--text-primary)">
              {t.value}
            </p>
            <div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 8px">
              <span style="font-size: 11px; line-height: 1.3; color: var(--text-tertiary)">{t.note}</span>
              <svg :if={t[:points]} width="64" height="22" viewBox="0 0 64 22" aria-hidden="true">
                <polyline
                  points={t.points}
                  fill="none"
                  style="stroke: var(--series-person); stroke-width: 1.5; stroke-linejoin: round; stroke-linecap: round"
                >
                </polyline>
                <circle
                  cx={t.last_x}
                  cy={t.last_y}
                  r="3"
                  style="fill: var(--accent-mark); stroke: var(--surface-1); stroke-width: 1.5"
                >
                </circle>
              </svg>
            </div>
          </section>
        </div>

        <div
          :if={@view == :charts}
          id="charts"
          phx-hook=".WeekHover"
          style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; height: 338px"
        >
          <section
            class="k-card"
            style="position: relative; display: flex; flex-direction: column; gap: 6px; padding: 14px 18px"
            aria-label="Inquiries per week, by route"
            id="chart-weeks"
          >
            <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 16px">
              <div style="min-width: 0">
                <h2 class="k-h3">Inquiries a week, and who priced them</h2>
                <p class="eh-caption" style="font-size: 12px">{@d.share_caption}</p>
              </div>
              <ul
                style="display: flex; gap: 14px; font-size: 12px; color: var(--text-secondary); white-space: nowrap"
                aria-label="Legend"
              >
                <li style="display: flex; align-items: center; gap: 6px">
                  <span style="width: 10px; height: 10px; border-radius: 2px; background: var(--accent-mark)"></span>Automatically
                </li>
                <li style="display: flex; align-items: center; gap: 6px">
                  <span style="width: 10px; height: 10px; border-radius: 2px; background: var(--series-person)"></span>A person
                </li>
              </ul>
            </div>
            <div style="position: relative; width: 640px; height: 260px">
              <svg
                width="640"
                height="260"
                viewBox="0 0 640 260"
                role="img"
                aria-label={"Stacked columns of inquiries per week: priced automatically below, needed a person above. #{@d.share_caption}."}
                style="position: absolute; left: 0; top: 0"
              >
                <line
                  :for={g <- @d.grid_a}
                  x1="32"
                  x2="632"
                  y1={g.y}
                  y2={g.y}
                  style="stroke: var(--border-faint)"
                >
                </line>
                <%= for w <- @d.weeks do %>
                  <rect class="k-band" data-week={w.index} x={w.band_x} y="0" width="50" height="236">
                  </rect>
                  <rect
                    class="k-grow-y"
                    x={w.bar_x}
                    y={w.auto_y}
                    width="24"
                    height={w.auto_h}
                    style={"fill: var(--accent-mark); --i: #{w.index}"}
                  >
                  </rect>
                  <path
                    class="k-grow-y"
                    d={w.person_path}
                    style={"fill: var(--series-person); --i: #{w.index}"}
                  >
                  </path>
                <% end %>
                <line x1="32" x2="632" y1="236.5" y2="236.5" style="stroke: var(--border-strong)">
                </line>
                <text
                  :if={@d.this_week?}
                  x="614"
                  y={@d.last_label_y}
                  text-anchor="middle"
                  style="fill: var(--text-primary); font-family: var(--mono); font-size: 10px"
                >
                  so far
                </text>
                <rect
                  :for={w <- @d.weeks}
                  data-hover={w.index}
                  x={w.band_x}
                  y="0"
                  width="50"
                  height="260"
                  fill="transparent"
                >
                </rect>
              </svg>
              <span
                :for={g <- @d.grid_a}
                class="k-mono"
                aria-hidden="true"
                style={"position: absolute; left: 0; width: 24px; text-align: right; top: #{g.top}px; font-size: 10px; line-height: 14px; color: var(--text-tertiary); pointer-events: none"}
              >
                {g.label}
              </span>
              <span
                :for={w <- @d.weeks}
                class="k-mono"
                aria-hidden="true"
                style={"position: absolute; top: 243px; left: #{w.band_x}px; width: 50px; text-align: center; font-size: 10px; line-height: 14px; color: var(--text-tertiary); pointer-events: none"}
              >
                {w.label}
              </span>
            </div>
            <div
              :for={w <- @d.weeks}
              class="k-well k-fade"
              data-tip={w.index}
              hidden
              style={"position: absolute; top: 64px; left: #{w.tip_left}px; width: 200px; padding: 10px 12px; display: flex; flex-direction: column; gap: 4px; background: var(--surface-3); border-color: var(--border-soft); pointer-events: none"}
            >
              <p class="eh-eyebrow" style="font-size: 10px">Week of {w.label}</p>
              <p style="font-size: 12px; color: var(--text-primary)">
                <span class="k-mono">{w.total}</span> inquiries
              </p>
              <p style="font-size: 12px; color: var(--text-secondary)">
                <span class="k-mono">{w.auto}</span>
                priced automatically, <span class="k-mono">{w.share}</span>
              </p>
              <p style="font-size: 12px; color: var(--text-secondary)">
                <span class="k-mono">{w.person}</span>
                needed a person, median <span class="k-mono">{w.median_label}</span>
              </p>
            </div>
          </section>

          <section
            class="k-card"
            style="position: relative; display: flex; flex-direction: column; gap: 6px; padding: 14px 18px"
            aria-label="Time to price or ask, against the 4-hour promise"
            id="chart-hours"
          >
            <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 16px">
              <div style="min-width: 0">
                <h2 class="k-h3">Hours to a price or a question</h2>
                <p class="eh-caption" style="font-size: 12px">One dot per inquiry a person handled</p>
              </div>
              <ul
                style="display: flex; gap: 12px; font-size: 12px; color: var(--text-secondary); white-space: nowrap"
                aria-label="Legend"
              >
                <li style="display: flex; align-items: center; gap: 6px">
                  <span style="width: 8px; height: 8px; border-radius: 50%; background: var(--series-person)"></span>Kept
                </li>
                <li style="display: flex; align-items: center; gap: 6px">
                  <span style="width: 8px; height: 8px; border-radius: 50%; background: var(--error-ink)"></span>Broken
                </li>
                <li style="display: flex; align-items: center; gap: 6px">
                  <span style="width: 12px; height: 2px; background: var(--accent-mark)"></span>Median
                </li>
              </ul>
            </div>
            <div style="position: relative; width: 640px; height: 260px">
              <svg
                width="640"
                height="260"
                viewBox="0 0 640 260"
                role="img"
                aria-label={"Dot strip of hours to a price or a question for the inquiries that needed a person, by week, against the 4-hour promise: #{@d.broken} broken, #{@d.suspended} suspended."}
                style="position: absolute; left: 0; top: 0"
              >
                <line
                  :for={g <- @d.grid_b}
                  x1="32"
                  x2="632"
                  y1={g.y}
                  y2={g.y}
                  style="stroke: var(--border-faint)"
                >
                </line>
                <rect
                  :for={w <- @d.weeks}
                  class="k-band"
                  data-week={w.index}
                  x={w.band_x}
                  y="0"
                  width="50"
                  height="236"
                >
                </rect>
                <line
                  x1="32"
                  x2="632"
                  y1="122"
                  y2="122"
                  style="stroke: var(--text-secondary); stroke-width: 1"
                >
                </line>
                <text
                  x="628"
                  y="116"
                  text-anchor="end"
                  style="fill: var(--text-primary); font-family: var(--mono); font-size: 10px"
                >
                  4 h promise
                </text>
                <%= for w <- @d.weeks, dot <- w.dots do %>
                  <circle
                    class={"k-appear k-dot-#{dot.kind}"}
                    data-week={w.index}
                    cx={dot.x}
                    cy={dot.y}
                    r="3.5"
                    style={"--i: #{w.index}"}
                  >
                  </circle>
                <% end %>
                <%= for w <- @d.weeks do %>
                  <line
                    :if={w.med_y}
                    class="k-fade"
                    x1={w.band_x + 15}
                    x2={w.band_x + 35}
                    y1={w.med_y}
                    y2={w.med_y}
                    style={"stroke: var(--accent-mark); stroke-width: 2.5; stroke-linecap: round; --i: #{w.index}"}
                  >
                  </line>
                  <rect
                    data-hover={w.index}
                    x={w.band_x}
                    y="0"
                    width="50"
                    height="260"
                    fill="transparent"
                  >
                  </rect>
                <% end %>
                <line x1="32" x2="632" y1="236.5" y2="236.5" style="stroke: var(--border-strong)">
                </line>
              </svg>
              <span
                :for={g <- @d.grid_b}
                class="k-mono"
                aria-hidden="true"
                style={"position: absolute; left: 0; width: 26px; text-align: right; top: #{g.top}px; font-size: 10px; line-height: 14px; color: var(--text-tertiary); pointer-events: none"}
              >
                {g.label}
              </span>
              <span
                :for={w <- @d.weeks}
                class="k-mono"
                aria-hidden="true"
                style={"position: absolute; top: 243px; left: #{w.band_x}px; width: 50px; text-align: center; font-size: 10px; line-height: 14px; color: var(--text-tertiary); pointer-events: none"}
              >
                {w.label}
              </span>
            </div>
            <div
              :for={w <- @d.weeks}
              class="k-well k-fade"
              data-tip={w.index}
              hidden
              style={"position: absolute; top: 64px; left: #{w.tip_left}px; width: 200px; padding: 10px 12px; display: flex; flex-direction: column; gap: 4px; background: var(--surface-3); border-color: var(--border-soft); pointer-events: none"}
            >
              <p class="eh-eyebrow" style="font-size: 10px">Week of {w.label}</p>
              <p style="font-size: 12px; color: var(--text-primary)">
                <span class="k-mono">{w.person}</span> needed a person
              </p>
              <p style="font-size: 12px; color: var(--text-secondary)">
                median <span class="k-mono">{w.median_label}</span>
              </p>
              <p style="font-size: 12px; color: var(--text-secondary)">
                <span class="k-mono">{w.broken}</span>
                broken · <span class="k-mono">{w.suspended}</span>
                suspended
              </p>
            </div>
          </section>
          <script :type={Phoenix.LiveView.ColocatedHook} name=".WeekHover">
            // Hovering a week lights it in both charts, dims the other weeks' dots, and shows its figures.
            export default {
              mounted() {
                const show = (week) => {
                  this.el.querySelectorAll(".k-band").forEach((el) => el.classList.toggle("is-hover", el.dataset.week === week))
                  this.el.querySelectorAll("circle[data-week]").forEach((el) => el.classList.toggle("k-dim", week !== null && el.dataset.week !== week))
                  this.el.querySelectorAll("[data-tip]").forEach((el) => { el.hidden = el.dataset.tip !== week })
                }
                this.el.addEventListener("mouseover", (e) => {
                  const target = e.target.closest("[data-hover]")
                  if (target) show(target.dataset.hover)
                })
                this.el.addEventListener("mouseleave", () => show(null))
                this.el.addEventListener("mouseout", (e) => {
                  if (!e.relatedTarget || !e.relatedTarget.closest("[data-hover]")) show(null)
                })
              }
            }
          </script>
        </div>

        <section
          :if={@view == :table}
          class="k-card k-fade"
          id="table"
          style="height: 338px; padding: 14px 18px; overflow: auto"
          aria-label="The same figures, as a table"
        >
          <table class="k-table" style="font-size: 12px">
            <thead>
              <tr>
                <th>Week of</th>
                <th class="num">Inquiries</th>
                <th class="num">Priced automatically</th>
                <th class="num">Share</th>
                <th class="num">Needed a person</th>
                <th class="num">Median to price or ask</th>
                <th class="num">Broken</th>
                <th class="num">Suspended</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={w <- @d.weeks}>
                <td class="k-mono">{w.label}</td>
                <td class="num">{w.total}</td>
                <td class="num">{w.auto}</td>
                <td class="num">{w.share}</td>
                <td class="num">{w.person}</td>
                <td class="num">{w.median_label}</td>
                <td class="num">{w.broken}</td>
                <td class="num">{w.suspended}</td>
              </tr>
            </tbody>
          </table>
        </section>

        <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px">
          <section
            class="k-card"
            style="display: flex; flex-direction: column; gap: 10px; padding: 14px 18px"
            aria-label="Why a person was needed"
            id="reasons"
          >
            <div>
              <h2 class="k-h3">Why a person was needed</h2>
              <p class="eh-caption" style="font-size: 12px">
                On {@d.person} lines; a line can carry several
              </p>
            </div>
            <ul style="display: flex; flex-direction: column; gap: 10px">
              <li
                :for={r <- @d.reason_bars}
                style="display: grid; grid-template-columns: 96px minmax(0, 1fr) 30px; gap: 10px; align-items: center"
              >
                <span style="font-size: 13px; color: var(--text-primary)">{r.label}</span>
                <span style="position: relative; height: 16px">
                  <span
                    class="k-grow"
                    style={"position: absolute; left: 0; top: 0; bottom: 0; width: #{r.pct}%; border-radius: 0 4px 4px 0; background: var(--series-person); --i: #{r.i}"}
                  ></span>
                </span>
                <span
                  class="k-mono"
                  style="font-size: 12px; color: var(--text-primary); text-align: right"
                >
                  {r.n}
                </span>
              </li>
            </ul>
            <div style="flex: 1"></div>
            <p
              class="eh-caption"
              style="font-size: 12px; display: flex; justify-content: space-between"
            >
              <span>Sent to an estimator <span class="k-mono k-ink">{@d.to_estimator}</span></span>
              <span>to an engineer <span class="k-mono k-ink">{@d.to_engineer}</span></span>
            </p>
          </section>

          <section
            class="k-card"
            style="display: flex; flex-direction: column; gap: 10px; padding: 14px 18px"
            aria-label="Where quotes went"
            id="funnel"
          >
            <div style="display: flex; justify-content: space-between; align-items: flex-start">
              <div>
                <h2 class="k-h3">Where the {@d.received} inquiries went</h2>
                <p class="eh-caption" style="font-size: 12px">Stage reached, 12 weeks</p>
              </div>
            </div>
            <ul style="display: flex; flex-direction: column; gap: 7px">
              <li
                :for={f <- @d.funnel_bars}
                style="display: grid; grid-template-columns: 86px minmax(0, 1fr) 30px; gap: 10px; align-items: center"
              >
                <span style="font-size: 12px; color: var(--text-secondary)">{f.label}</span>
                <span style="position: relative; height: 12px">
                  <span
                    class="k-grow"
                    style={"position: absolute; left: 0; top: 0; bottom: 0; width: #{f.pct}%; border-radius: 0 3px 3px 0; background: var(--series-person); --i: #{f.i}"}
                  ></span>
                </span>
                <span
                  class="k-mono"
                  style="font-size: 12px; color: var(--text-primary); text-align: right"
                >
                  {f.n}
                </span>
              </li>
            </ul>
            <div style="flex: 1"></div>
            <div style="display: flex; flex-direction: column; gap: 6px">
              <span style="display: flex; gap: 2px; height: 8px" aria-hidden="true">
                <span style={"flex: #{@d.accepted}; border-radius: 4px 0 0 4px; background: var(--accent-mark)"}></span>
                <span style={"flex: #{@d.declined}; background: var(--series-person)"}></span>
                <span style={"flex: #{@d.lapsed}; border-radius: 0 4px 4px 0; background: var(--error-ink)"}></span>
              </span>
              <p style="display: flex; gap: 14px; font-size: 11px; color: var(--text-secondary)">
                <span style="display: flex; align-items: center; gap: 5px">
                  <span style="width: 8px; height: 8px; border-radius: 2px; background: var(--accent-mark)"></span>Accepted
                  <span class="k-mono k-ink">{@d.accepted}</span>
                </span>
                <span style="display: flex; align-items: center; gap: 5px">
                  <span style="width: 8px; height: 8px; border-radius: 2px; background: var(--series-person)"></span>Declined
                  <span class="k-mono k-ink">{@d.declined}</span>
                </span>
                <span style="display: flex; align-items: center; gap: 5px">
                  <span style="width: 8px; height: 8px; border-radius: 2px; background: var(--error-ink)"></span>Lapsed
                  <span class="k-mono k-ink">{@d.lapsed}</span>
                </span>
              </p>
            </div>
          </section>
        </div>
      </main>
    </Layouts.shell>
    """
  end

  # This week's window is the page's own path, so it holds no `to`.
  defp weeks_path(monday, %{this_week: monday}), do: ~p"/dashboard"
  defp weeks_path(monday, _window), do: ~p"/dashboard?#{[to: Date.to_iso8601(monday)]}"
end
