defmodule KestrowSales.PeopleTest do
  use ExUnit.Case, async: true

  alias EhOsContract.Actor

  # The people `config/test.exs` gives the static directory, which stands in for EHOS's; one of
  # them has no name, and is left out.
  test "names every person EHOS holds a name for, by their id" do
    assert KestrowSales.People.names(Actor.credential("u-ruth", [])) ==
             {:ok, %{"u-ruth" => "Ruth Ellison", "u-tom" => "Tom Hadley"}}
  end
end
