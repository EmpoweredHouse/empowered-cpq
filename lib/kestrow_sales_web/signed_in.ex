defmodule KestrowSalesWeb.SignedIn do
  @moduledoc """
  The pages' `on_mount`: the person signed in through EHOS, from the session the router's
  `:signed_in` pipeline let through. It assigns the actor, the person as the top bar shows them
  (`KestrowSalesWeb.Person`), and the session map, which a page hands `KestrowSales.Quoting` to
  reach field service as the person and never renders. A session that names nobody any more is
  sent to sign in again.

  A page asks for the actor again (`actor/1`) on each event that issues a command, since a
  credential lives ten minutes.

  While a page is open its `now` moves on at each minute, so the top bar's clock and what a page
  counts from it (a promise's time left) do not stop at the time the page opened.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1, redirect: 2]

  alias EhosContract.Auth.Session
  alias KestrowSales.Clock
  alias KestrowSalesWeb.Person

  @minute {__MODULE__, :minute}

  @doc false
  def on_mount(:default, _params, session, socket) do
    case Session.actor(session) do
      {:ok, actor} ->
        {:cont,
         socket
         |> assign(:shell, true)
         |> assign(:actor, actor)
         |> assign(:ehos_session, session)
         |> assign(:person, Person.of(actor))
         |> clock()}

      {:error, _refusal} ->
        {:halt, redirect(socket, to: "/auth/ehos/sign-in")}
    end
  end

  defp clock(socket) do
    if connected?(socket) do
      next_minute()
      attach_hook(socket, :clock, :handle_info, &minute/2)
    else
      socket
    end
  end

  defp minute(@minute, socket) do
    next_minute()
    {:halt, assign(socket, :now, Clock.current().now())}
  end

  defp minute(_message, socket), do: {:cont, socket}

  defp next_minute,
    do:
      Process.send_after(self(), @minute, 60_000 - rem(System.system_time(:millisecond), 60_000))

  @doc "The message that moves a page's `now` on, as the minute turns."
  @spec minute() :: {module(), :minute}
  def minute, do: @minute

  @doc """
  The actor of the session again, renewed when its credential is about to lapse:
  `{:error, refusal}` once the session names nobody.
  """
  @spec actor(Phoenix.LiveView.Socket.t()) :: {:ok, EhosContract.Actor.t()} | {:error, term()}
  def actor(socket), do: Session.actor(socket.assigns.ehos_session)
end
