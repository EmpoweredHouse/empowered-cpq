defmodule KestrowSalesWeb.QuoteLive do
  @moduledoc """
  A quote, at `/quotes/:quote_id`, on the screen its stage calls for: the estimator's task while
  a line waits for an estimator, the engineer's review while a line waits for an engineer, else
  the quote priced; and at `/quotes/:quote_id/send`, send and decide. A quote not read yet opens
  as its inquiry. Each command is the person's, through `KestrowSales.Quoting`; field service is
  reached as the person, in the background, while the step shows its progress.
  """
  use KestrowSalesWeb, :live_view

  alias KestrowSales.{Clock, Quoting}
  alias KestrowSalesWeb.{EngineerComponents, EstimatorComponents, QuoteComponents, Refusal}
  alias KestrowSalesWeb.{SendComponents, SignedIn}

  # One pass of the progress bar: a call to field service shows at least this long.
  @pass 1_400
  # Reading an order again, after a handover or on Refresh, shows its bar this long at least, as
  # the design's refresh does; the read as the page opens shows the progress at once.
  @order_pass 900

  @impl true
  def mount(%{"quote_id" => quote_id}, _session, socket) do
    socket =
      assign(socket,
        quote_id: quote_id,
        now: Clock.current().now(),
        estimate: :idle,
        site_form: nil,
        site_error: nil,
        handover: :idle,
        order: nil,
        decline_form: nil,
        error: nil,
        task: %{},
        decision: nil,
        names: %{}
      )

    case Quoting.quote_detail(socket.assigns.actor, quote_id) do
      {:ok, quote} ->
        {:ok, socket |> assign(:quote, quote) |> assign(:page_title, quote.reference)}

      {:error, reason} ->
        {:ok, socket |> put_flash(:error, Refusal.message(reason)) |> push_navigate(to: ~p"/")}
    end
  end

  @impl true
  def handle_params(_params, _uri, %{assigns: %{quote: quote}} = socket) do
    case screen(socket.assigns.live_action, quote) do
      :inquiry ->
        {:noreply, push_navigate(socket, to: ~p"/inquiries/#{quote.quote_id}", replace: true)}

      screen ->
        {:noreply, socket |> assign(:screen, screen) |> opened(screen)}
    end
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  defp screen(:send, _quote), do: :send

  # Nothing read: the inquiry's page offers to fill the line by hand, which is this task.
  defp screen(:show, %{status: :received, lines: []}), do: :estimator
  defp screen(:show, %{status: status}) when status in [:received, :read], do: :inquiry

  defp screen(:show, %{status: :in_review, lines: lines}) do
    if Enum.any?(lines, &(&1.progress == :with_estimator)) or
         not Enum.any?(lines, &(&1.progress == :with_engineer)),
       do: :estimator,
       else: :engineer
  end

  defp screen(:show, _quote), do: :quote

  defp opened(socket, :send) do
    if connected?(socket) and socket.assigns.quote.status == :handed_over,
      do: read_order(socket, 0),
      else: socket
  end

  defp opened(socket, :quote),
    do: assign(socket, :site_form, open_site_form(socket.assigns.quote))

  defp opened(socket, :estimator), do: EstimatorComponents.opened(socket)

  # The engineer who decided a line is named by EHOS's people; none when EHOS does not say.
  defp opened(socket, :engineer) do
    case KestrowSales.People.names(socket.assigns.actor) do
      {:ok, names} -> assign(socket, :names, names)
      {:error, _reason} -> assign(socket, :names, %{})
    end
  end

  # The site's form is open while the site is not confirmed and the quote can change.
  defp open_site_form(quote) do
    if KestrowSalesWeb.QuoteView.site_confirmed?(quote) or
         quote.status not in [:priced, :in_review],
       do: nil,
       else: site_form(quote)
  end

  defp site_form(quote), do: to_form(QuoteComponents.site_values(quote), as: :site)

  # Events of the quote screen.

  @impl true
  def handle_event("edit_site", _params, socket),
    do: {:noreply, assign(socket, site_form: site_form(socket.assigns.quote), site_error: nil)}

  def handle_event("cancel_site", _params, socket),
    do: {:noreply, assign(socket, site_form: nil, site_error: nil)}

  def handle_event("confirm_site", %{"site" => params}, socket) do
    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, _receipt} <- Quoting.confirm_site(actor, socket.assigns.quote_id, params) do
      {:noreply, socket |> assign(site_form: nil, site_error: nil) |> reread()}
    else
      {:error, reason} ->
        {:noreply,
         assign(socket,
           site_form: to_form(params, as: :site),
           site_error: Refusal.message(reason)
         )}
    end
  end

  def handle_event("check_window", _params, socket) do
    %{actor: actor, ehos_session: session, quote_id: id} = socket.assigns

    {:noreply,
     socket
     |> assign(:estimate, :asking)
     |> start_async(:estimate, fn ->
       at_least(@pass, fn -> Quoting.estimate_installation(actor, session, id) end)
     end)}
  end

  # Events of send and decide.

  def handle_event("send_quote", _params, socket) do
    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, _receipt} <- Quoting.send_quote(actor, socket.assigns.quote_id) do
      {:noreply, socket |> assign(:error, nil) |> reread()}
    else
      {:error, reason} -> {:noreply, assign(socket, :error, Refusal.message(reason))}
    end
  end

  def handle_event("open_decline", _params, socket),
    do: {:noreply, assign(socket, :decline_form, to_form(%{"note" => ""}, as: :decline))}

  def handle_event("close_decline", _params, socket),
    do: {:noreply, assign(socket, :decline_form, nil)}

  def handle_event("decline", %{"decline" => params}, socket) do
    with {:ok, actor} <- SignedIn.actor(socket),
         {:ok, _receipt} <- Quoting.record_decline(actor, socket.assigns.quote_id, params) do
      {:noreply, socket |> assign(decline_form: nil, error: nil) |> reread()}
    else
      {:error, reason} -> {:noreply, assign(socket, :error, Refusal.message(reason))}
    end
  end

  def handle_event("accept", _params, socket),
    do: {:noreply, hand_over(socket, &Quoting.record_acceptance/3)}

  def handle_event("retry", _params, socket),
    do: {:noreply, hand_over(socket, &Quoting.hand_over/3)}

  def handle_event("refresh", _params, socket), do: {:noreply, read_order(socket, @order_pass)}

  def handle_event(event, params, %{assigns: %{screen: :estimator}} = socket),
    do: EstimatorComponents.handle_event(event, params, socket)

  def handle_event(event, params, %{assigns: %{screen: :engineer}} = socket),
    do: EngineerComponents.handle_event(event, params, socket)

  defp hand_over(socket, call) do
    %{actor: actor, ehos_session: session, quote_id: id} = socket.assigns

    socket
    |> assign(handover: :handing, error: nil)
    |> start_async(:handover, fn -> at_least(@pass, fn -> call.(actor, session, id) end) end)
  end

  defp read_order(socket, at_least) do
    %{actor: actor, ehos_session: session, quote_id: id} = socket.assigns
    last = last_read(socket.assigns.order)

    socket
    |> assign(:order, :reading)
    |> assign(:last_read, last)
    |> start_async(:order, fn ->
      at_least(at_least, fn -> Quoting.order_status(actor, session, id) end)
    end)
  end

  defp last_read({:ok, _status, at}), do: at
  defp last_read({:error, at}), do: at
  defp last_read(_order), do: nil

  @impl true
  def handle_async(:estimate, {:ok, {:ok, _estimate}}, socket),
    do: {:noreply, socket |> assign(:estimate, :idle) |> reread()}

  def handle_async(:estimate, {:ok, {:error, reason}}, socket),
    do: {:noreply, assign(socket, :estimate, {:failed, estimate_failure(reason)})}

  def handle_async(:estimate, {:exit, _reason}, socket),
    do: {:noreply, assign(socket, :estimate, {:failed, estimate_failure(:unavailable)})}

  def handle_async(:handover, {:ok, {:ok, _order_id}}, socket),
    do: {:noreply, socket |> assign(:handover, :idle) |> reread() |> read_order(@order_pass)}

  def handle_async(:handover, {:ok, {:error, {:handover_pending, reason}}}, socket),
    do: {:noreply, socket |> assign(:handover, {:failed, reason}) |> reread()}

  def handle_async(:handover, {:ok, {:error, reason}}, socket),
    do: {:noreply, assign(socket, handover: :idle, error: Refusal.message(reason))}

  def handle_async(:handover, {:exit, _reason}, socket),
    do: {:noreply, assign(socket, :handover, {:failed, :unavailable})}

  def handle_async(:order, {:ok, {:ok, status}}, socket),
    do: {:noreply, assign(socket, :order, {:ok, status, Clock.current().now()})}

  def handle_async(:order, _failed, socket),
    do: {:noreply, assign(socket, :order, {:error, socket.assigns[:last_read]})}

  def handle_async(name, result, socket),
    do: EstimatorComponents.handle_async(name, result, socket)

  defp estimate_failure(:no_crew_free),
    do: "No qualified crew found for these dates. Nothing was recorded."

  defp estimate_failure(:unavailable), do: "Field service did not answer. Nothing was recorded."
  defp estimate_failure(reason), do: Refusal.message(reason)

  @doc false
  # Reads the quote again, after a command or a call, with the time now.
  def reread(socket) do
    case Quoting.quote_detail(socket.assigns.actor, socket.assigns.quote_id) do
      {:ok, quote} -> assign(socket, quote: quote, now: Clock.current().now())
      {:error, reason} -> put_flash(socket, :error, Refusal.message(reason))
    end
  end

  defp at_least(ms, fun) do
    started = System.monotonic_time(:millisecond)
    result = fun.()
    rest = ms - (System.monotonic_time(:millisecond) - started)
    if rest > 0, do: Process.sleep(rest)
    result
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.shell
      flash={@flash}
      person={@person}
      now={@now}
      new_inquiry={@screen != :engineer}
    >
      <%= case @screen do %>
        <% :quote -> %>
          <QuoteComponents.quote_screen
            quote={@quote}
            now={@now}
            person={@person}
            estimate={@estimate}
            site_form={@site_form}
            site_error={@site_error}
            request={request(@quote)}
          />
        <% :send -> %>
          <SendComponents.send_screen
            quote={@quote}
            now={@now}
            person={@person}
            handover={@handover}
            order={@order}
            decline_form={@decline_form}
            error={@error}
          />
        <% :estimator -> %>
          <EstimatorComponents.estimator_screen
            quote={@quote}
            now={@now}
            person={@person}
            task={@task}
            site_form={@site_form}
            site_error={@site_error}
          />
        <% :engineer -> %>
          <EngineerComponents.engineer_screen
            quote={@quote}
            now={@now}
            person={@person}
            decision={@decision}
            names={@names}
          />
      <% end %>
    </Layouts.shell>
    """
  end

  defp request(%{status: :priced} = quote) do
    with true <- KestrowSalesWeb.QuoteView.site_confirmed?(quote),
         {:ok, request} <- Quoting.estimate_request(quote) do
      request
    else
      _not_confirmed -> nil
    end
  end

  defp request(_quote), do: nil
end
