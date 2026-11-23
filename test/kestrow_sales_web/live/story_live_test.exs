defmodule KestrowSalesWeb.StoryLiveTest do
  use KestrowSalesWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowSalesWeb.Pages

  test "the story board tells the story across both applications, reading nothing", %{
    conn: conn
  } do
    {:ok, view, _html} = conn |> signed_in("u-ruth", :engineer) |> live(~p"/story")

    assert has_element?(view, "#story", "One inquiry, two applications, one agreement")
    assert has_element?(view, "#story", "1 · estimate_installation_window")
    refute has_element?(view, "#k-app")
  end
end
