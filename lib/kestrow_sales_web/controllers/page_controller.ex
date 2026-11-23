defmodule KestrowSalesWeb.PageController do
  use KestrowSalesWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
