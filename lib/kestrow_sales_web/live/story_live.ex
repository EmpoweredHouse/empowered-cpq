defmodule KestrowSalesWeb.StoryLive do
  @moduledoc """
  The story board, the Sales design's first frame: one inquiry across both applications, the two
  calls and the one event between them, and the promises each keeps. Static, as the design draws it on a 1440 x 900
  board: no reads, no commands, no motion.
  """
  use KestrowSalesWeb, :live_view

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Story")}

  @impl true
  def render(assigns) do
    ~H"""
    <div
      class="k-app k-ambient"
      id="story"
      style="display: block; position: relative; width: 1440px; height: 900px"
    >
      <%!-- Background bands --%>
      <div style="position: absolute; left: 64px; top: 168px; width: 1312px; height: 220px; box-sizing: border-box; background: var(--surface-1); border: 1px solid var(--border-faint); border-radius: 16px">
      </div>
      <div style="position: absolute; left: 64px; top: 556px; width: 1312px; height: 220px; box-sizing: border-box; background: var(--surface-1); border: 1px solid var(--border-faint); border-radius: 16px">
      </div>
      <div style="position: absolute; left: 64px; top: 792px; width: 1312px; height: 44px; box-sizing: border-box; border: 1px solid var(--border-soft); border-radius: 10px">
      </div>

      <%!-- Arrows: Sales --%>
      <svg
        role="img"
        aria-label="From Inquiry to Reader prefills"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 236px; top: 284px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-1"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-1)"></path></svg>
      <svg
        role="img"
        aria-label="From Reader prefills to Rules decide"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 420px; top: 284px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-2"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-2)"></path></svg>
      <svg
        role="img"
        aria-label="From Rules decide to Priced quote"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 604px; top: 284px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-3"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-3)"></path></svg>
      <svg
        role="img"
        aria-label="From Priced quote to Sent"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 788px; top: 284px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-4"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-4)"></path></svg>
      <svg
        role="img"
        aria-label="From Sent to Accepted"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 972px; top: 284px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-5"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-5)"></path></svg>
      <svg
        role="img"
        aria-label="From Accepted to Progress"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 1156px; top: 284px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-6"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-6)"></path></svg>

      <%!-- Arrows: Field service --%>
      <svg
        role="img"
        aria-label="From Roster to Estimate"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 604px; top: 660px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-7"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-7)"></path></svg>
      <svg
        role="img"
        aria-label="From Order accepted to Installation"
        width="47"
        height="8"
        viewBox="0 0 47 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 1156px; top: 660px; width: 47px; height: 8px; overflow: visible; fill: none; stroke: var(--text-tertiary); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-8"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#87837a"
            stroke="none"
            style="stroke: none; fill: #87837a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 0 4 L 43 4" marker-end="url(#dc-arrow-head-filled-8)"></path></svg>

      <%!-- Arrows: the three calls that cross --%>
      <svg
        role="img"
        aria-label="From Priced quote down to Estimate: Sales asks estimate_installation_window as the signed-in person"
        width="8"
        height="251"
        viewBox="0 0 8 251"
        preserveAspectRatio="none"
        style="position: absolute; left: 693px; top: 350px; width: 8px; height: 251px; overflow: visible; fill: none; stroke: var(--accent-mark); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-9"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#5a8a1a"
            stroke="none"
            style="stroke: none; fill: #5a8a1a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 4 0 L 4 247" marker-end="url(#dc-arrow-head-filled-9)"></path></svg>
      <svg
        role="img"
        aria-label="From Estimate back up to Priced quote: the estimate, not confirmed"
        width="8"
        height="251"
        viewBox="0 0 8 251"
        preserveAspectRatio="none"
        style="position: absolute; left: 739px; top: 351px; width: 8px; height: 251px; overflow: visible; fill: none; stroke: var(--accent-mark); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-10"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#5a8a1a"
            stroke="none"
            style="stroke: none; fill: #5a8a1a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 4 251 L 4 4" marker-end="url(#dc-arrow-head-filled-10)"></path></svg>
      <svg
        role="img"
        aria-label="From Accepted down to Order accepted: Sales publishes order_handed_over, which field service takes"
        width="8"
        height="251"
        viewBox="0 0 8 251"
        preserveAspectRatio="none"
        style="position: absolute; left: 1084px; top: 350px; width: 8px; height: 251px; overflow: visible; fill: none; stroke: var(--accent-mark); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-11"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#5a8a1a"
            stroke="none"
            style="stroke: none; fill: #5a8a1a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 4 0 L 4 247" marker-end="url(#dc-arrow-head-filled-11)"></path></svg>
      <svg
        role="img"
        aria-label="From Installation up to Progress: Sales reads order_status as the signed-in person"
        width="8"
        height="251"
        viewBox="0 0 8 251"
        preserveAspectRatio="none"
        style="position: absolute; left: 1268px; top: 351px; width: 8px; height: 251px; overflow: visible; fill: none; stroke: var(--accent-mark); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"
      ><defs>
        <marker
          id="dc-arrow-head-filled-12"
          orient="auto"
          markerWidth="5"
          markerHeight="5"
          refX="2"
          refY="2"
          overflow="visible"
        >
          <path
            d="M0 0 L4 2 L0 4 Z"
            fill="#5a8a1a"
            stroke="none"
            style="stroke: none; fill: #5a8a1a; fill: context-stroke"
          >
          </path>
        </marker>
      </defs><path d="M 4 251 L 4 4" marker-end="url(#dc-arrow-head-filled-12)"></path></svg>

      <%!-- Promise brackets (plain lines) --%>
      <svg
        aria-hidden="true"
        width="580"
        height="8"
        viewBox="0 0 580 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 100px; top: 374px; width: 580px; height: 8px; overflow: visible; fill: none; stroke: var(--border-strong); stroke-width: 1"
      ><path d="M 0.5 0 L 0.5 4 L 579.5 4 L 579.5 0"></path></svg>
      <svg
        aria-hidden="true"
        width="236"
        height="8"
        viewBox="0 0 236 8"
        preserveAspectRatio="none"
        style="position: absolute; left: 836px; top: 374px; width: 236px; height: 8px; overflow: visible; fill: none; stroke: var(--border-strong); stroke-width: 1"
      ><path d="M 0.5 0 L 0.5 4 L 235.5 4 L 235.5 0"></path></svg>

      <%!-- Cards: Sales --%>
      <div style="position: absolute; left: 100px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Inquiry</b><br />Email or WhatsApp, in the customer's own words<br /><span
          class="k-mono"
          style="font-size: 11px; color: var(--text-tertiary)"
        >KQ-0147</span></span>
      </div>
      <div style="position: absolute; left: 284px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Reader prefills</b><br />AI reads each value, how sure it is, and the words. It never decides</span>
      </div>
      <div style="position: absolute; left: 468px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Rules decide</b><br />Priced automatically, or to an estimator, or to an engineer</span>
      </div>
      <div style="position: absolute; left: 652px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Priced quote</b><br />Components, labour, margin. No discounts<br /><span
          class="k-mono"
          style="font-size: 11px; color: var(--text-primary)"
        >£30,750.72</span></span>
      </div>
      <div style="position: absolute; left: 836px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Sent</b><br />With the window as an estimate. Valid 14 days</span>
      </div>
      <div style="position: absolute; left: 1020px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Accepted</b><br />Handed over to field service as an order<br /><span
          class="k-mono"
          style="font-size: 11px; color: var(--text-primary)"
        >KO-0093</span></span>
      </div>
      <div style="position: absolute; left: 1204px; top: 226px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Progress</b><br />Read from field service. Sales keeps no copy</span>
      </div>

      <%!-- Cards: Field service --%>
      <div style="position: absolute; left: 468px; top: 602px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Roster</b><br />Installers, qualifications valid through the job, days off</span>
      </div>
      <div style="position: absolute; left: 652px; top: 602px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Estimate</b><br />Earliest start a qualified crew of two could make<br /><span
          class="k-mono"
          style="font-size: 11px; color: var(--text-primary)"
        >18–25 Jan · crew</span></span>
      </div>
      <div style="position: absolute; left: 1020px; top: 602px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Order accepted</b><br />Under the id Sales gave it, once, whatever the retries</span>
      </div>
      <div style="position: absolute; left: 1204px; top: 602px; width: 136px; height: 124px; box-sizing: border-box; padding: 12px; display: flex; align-items: flex-start; background: var(--surface-3); border: 1px solid var(--border-soft); border-radius: 10px; font-size: 12px; line-height: 1.4; color: var(--text-secondary)">
        <span><b style="font-size: 14px; color: var(--text-primary)">Installation</b><br />A planner confirms the window, its only commitment; then kit and crew</span>
      </div>

      <%!-- Labels --%>
      <div style="position: absolute; left: 64px; top: 48px; width: 900px">
        <p class="eh-eyebrow">
          Kestrow &amp; Sons Ltd · fire and security doorsets · the Midlands and the North
        </p>
      </div>
      <div style="position: absolute; left: 64px; top: 70px; width: 900px; font-size: 40px; font-weight: 500; letter-spacing: -0.03em; line-height: 1.1; color: var(--text-primary)">
        One inquiry, two applications, one agreement
      </div>
      <div style="position: absolute; left: 64px; top: 122px; width: 1200px; font-size: 15px; line-height: 1.5; color: var(--text-secondary)">
        Sales turns a customer's words into a priced quote. Field service turns an accepted quote into installed doors. Each runs on EHOS, checked against its own contract.
      </div>
      <div style="position: absolute; left: 1100px; top: 52px; width: 276px; text-align: right; display: flex; flex-direction: column; gap: 4px">
        <span class="eh-record">Story date · Wed 25 Nov 2026</span>
        <span class="eh-caption" style="font-size: 12px">Fictional company, people and figures</span>
      </div>

      <div style="position: absolute; left: 84px; top: 180px; width: 600px; display: flex; align-items: baseline; gap: 12px">
        <span class="eh-eyebrow" style="color: var(--text-primary)">Kestrow Sales</span><span
          class="eh-record"
          style="font-size: 11px"
        >kestrow-sales · Ruth Ellison, estimator · Tom Hadley, engineer</span>
      </div>
      <div style="position: absolute; left: 84px; top: 568px; width: 700px; display: flex; align-items: baseline; gap: 12px">
        <span class="eh-eyebrow" style="color: var(--text-primary)">Kestrow field service</span><span
          class="eh-record"
          style="font-size: 11px"
        >kestrow-field-service · Rachel Hirst, planner</span>
      </div>

      <div style="position: absolute; left: 100px; top: 357px; width: 340px; font-family: var(--mono); font-size: 11px; line-height: 14px; color: var(--text-secondary)">
        Promise · a price or a question within 4 h
      </div>
      <div style="position: absolute; left: 836px; top: 357px; width: 236px; font-family: var(--mono); font-size: 11px; line-height: 14px; color: var(--text-secondary)">
        Promise · an answer in 14 days
      </div>

      <div style="position: absolute; left: 100px; top: 410px; width: 330px; font-size: 13px; line-height: 1.5; color: var(--text-secondary)">
        Between the two, two calls and one event. Each call is made as the person signed in to Sales, with the credential EHOS issued them; the accepted quote crosses as an event. Neither reads the other's data.
      </div>

      <div style="position: absolute; left: 445px; top: 434px; width: 240px; text-align: right; font-size: 12px; line-height: 1.45; color: var(--text-secondary)">
        <span class="k-mono" style="font-size: 12px; color: var(--text-primary)">1 · estimate_installation_window</span><br />a query, as Ruth Ellison, before sending<br />answer: estimated, not confirmed
      </div>
      <div style="position: absolute; left: 856px; top: 434px; width: 220px; text-align: right; font-size: 12px; line-height: 1.45; color: var(--text-secondary)">
        <span class="k-mono" style="font-size: 12px; color: var(--text-primary)">2 · order_handed_over</span><br />an event, which field service takes<br />once the customer accepts
      </div>
      <div style="position: absolute; left: 1100px; top: 434px; width: 160px; text-align: right; font-size: 12px; line-height: 1.45; color: var(--text-secondary)">
        <span class="k-mono" style="font-size: 12px; color: var(--text-primary)">3 · order_status</span><br />a query, as Ruth Ellison<br />stage, window, kit, crew
      </div>

      <div style="position: absolute; left: 64px; top: 792px; width: 1312px; height: 44px; display: flex; align-items: center; justify-content: center; gap: 10px; font-size: 13px; color: var(--text-secondary)">
        <span class="eh-eyebrow" style="color: var(--text-primary)">EHOS</span><span>issues each person's credential, runs both applications, and checks each against its contract: its events, its rules, and the promises it measures</span>
      </div>
    </div>
    """
  end
end
