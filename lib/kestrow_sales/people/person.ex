defmodule KestrowSales.People.Person do
  @moduledoc "Names a person: the name given is the one the pages show, until it is given again."

  use KestrowSales.Contracts.People, aggregate: :person

  @impl true
  def name_person(%NamePerson{} = command, _state),
    do: emit(%Named{person_id: command.person_id, full_name: command.full_name})
end
