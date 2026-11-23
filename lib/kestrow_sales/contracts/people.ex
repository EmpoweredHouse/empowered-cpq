defmodule KestrowSales.Contracts.People do
  @moduledoc """
  The names of the people who work in the application. A credential EHOS issues carries a
  person's id and nothing more, so the pages show a person by the name an administrator gave
  that id. Naming an id again renames the person.
  """

  use EhOsContract.Contract,
    domain: KestrowSales.Domain,
    context: :people,
    id: "kestrow-sales.people"

  aggregate :person, "A person who works in the application" do
    identity :person_id

    command :name_person, "Name a person",
      by: [:administrator, :sample_data],
      emits: :named do
      field :full_name, :string, label: "The name the pages show"
    end

    event :named, "Person named" do
      field :full_name, :string
    end
  end

  read_model :people, "People",
    projects: [:named],
    table: "kestrow_sales_people",
    key: :person_id do
    field :person_id, :id
    field :full_name, :string
  end

  query :people, "Everyone named, by name",
    reads: :people,
    by: [:estimator, :engineer, :administrator]

  scenario "the people are listed by name" do
    given :named, %{person_id: "p-tom", full_name: "Tom Hadley"}
    given :named, %{person_id: "p-ruth", full_name: "Ruth Ellison"}
    query :people, %{}

    answers [
      %{person_id: "p-ruth", full_name: "Ruth Ellison"},
      %{person_id: "p-tom", full_name: "Tom Hadley"}
    ]
  end

  scenario "an administrator names a person" do
    command :name_person, %{full_name: "Ruth Ellison"}
    expect :named, %{full_name: "Ruth Ellison"}
  end

  scenario "a person named again takes the new name" do
    given :named, %{full_name: "Ruth Elison"}
    command :name_person, %{full_name: "Ruth Ellison"}
    expect :named, %{full_name: "Ruth Ellison"}
  end
end
