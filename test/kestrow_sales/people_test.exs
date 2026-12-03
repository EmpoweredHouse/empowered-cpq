defmodule KestrowSales.PeopleTest do
  use ExUnit.Case, async: true

  use Hammox.Protect, module: KestrowSales.PeopleImpl, behaviour: KestrowSales.People

  import Hammox

  alias EhosContract.Actor

  setup :verify_on_exit!

  @reader Actor.credential("u-ruth", ["kestrow-sales.pipeline"])

  # The people `config/test.exs` gives the static directory, which stands in for EHOS's; one of
  # them has no name, and is left out.
  test "names every person EHOS holds a name for, by their id" do
    assert names(@reader) == {:ok, %{"u-ruth" => "Ruth Ellison", "u-tom" => "Tom Hadley"}}
  end

  test "is refused to someone who does not work the pipeline" do
    assert names(Actor.credential("u-stranger", [])) == {:error, :missing_capability}
  end

  test "answers what the chosen implementation answers, EHOS's refusal before agreement too" do
    expect(KestrowSales.PeopleMock, :names, fn @reader -> {:error, :not_agreed} end)

    assert KestrowSales.People.names(@reader) == {:error, :not_agreed}
  end
end
