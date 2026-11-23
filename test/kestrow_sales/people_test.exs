defmodule KestrowSales.PeopleTest do
  use KestrowSales.DataCase, async: false

  alias EhOsContract.Actor
  alias KestrowSales.Contracts.People
  alias KestrowSales.Contracts.People.Commands.NamePerson

  test "names every person named, by their id" do
    for {id, name} <- [{"p-ruth", "Ruth Ellison"}, {"p-tom", "Tom Hadley"}] do
      {:ok, _receipt} =
        EhOsContract.dispatch(People, %NamePerson{person_id: id, full_name: name},
          actor: Actor.system(:sample_data)
        )
    end

    estimator = Actor.credential("u-estimator", ["kestrow-sales.people"])

    assert KestrowSales.People.names(estimator) ==
             {:ok, %{"p-ruth" => "Ruth Ellison", "p-tom" => "Tom Hadley"}}
  end

  test "is refused to a person who may not read the names" do
    assert {:error, _refused} = KestrowSales.People.names(Actor.credential("u-nobody", []))
  end
end
