defmodule KestrowSalesWeb.DashboardLive do
  @moduledoc "A page of the Sales design, built in a commit that follows."
  use KestrowSalesWeb, :live_view

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def render(assigns), do: ~H"<div></div>"
end
