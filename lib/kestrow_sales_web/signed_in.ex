defmodule KestrowSalesWeb.SignedIn do
  @moduledoc """
  The pages' `on_mount`: the person signed in through EHOS, from the session the router's
  `:signed_in` pipeline let through. It assigns the actor, the person as the top bar shows them
  (`KestrowSalesWeb.Person`), and the session map, which a page hands `KestrowSales.Quoting` to
  reach field service as the person and never renders. A session that names nobody any more is
  sent to sign in again.

  A page asks for the actor again (`actor/1`) on each event that issues a command, since a
  credential lives ten minutes.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [redirect: 2]

  alias EhOsContract.Auth.Session
  alias KestrowSalesWeb.Person

  @doc false
  def on_mount(:default, _params, session, socket) do
    case Session.actor(session) do
      {:ok, actor} ->
        {:cont,
         socket
         |> assign(:shell, true)
         |> assign(:actor, actor)
         |> assign(:ehos_session, session)
         |> assign(:person, Person.of(actor))}

      {:error, _refusal} ->
        {:halt, redirect(socket, to: "/auth/ehos/sign-in")}
    end
  end

  @doc """
  The actor of the session again, renewed when its credential is about to lapse:
  `{:error, refusal}` once the session names nobody.
  """
  @spec actor(Phoenix.LiveView.Socket.t()) :: {:ok, EhOsContract.Actor.t()} | {:error, term()}
  def actor(socket), do: Session.actor(socket.assigns.ehos_session)
end
