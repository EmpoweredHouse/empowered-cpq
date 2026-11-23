defmodule KestrowSales.People.Names do
  @moduledoc """
  The people as the pages name them: one row a person, with the last name given. In the
  transaction of each naming, so a page shows a name as soon as it is given.
  """

  use KestrowSales.Contracts.People, read_model: :people

  @impl true
  def named(%Named{} = event) do
    repo().insert_all(Row, [%{person_id: event.person_id, full_name: event.full_name}],
      on_conflict: {:replace, [:full_name]},
      conflict_target: [:person_id]
    )

    :ok
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end

defmodule KestrowSales.People.Everyone do
  @moduledoc "Everyone named, by name."

  use KestrowSales.Contracts.People, query: :people

  import Ecto.Query

  @impl true
  def people(%People{}, _ctx),
    do: from(r in Row, order_by: [asc: r.full_name]) |> EhOsContract.Config.fetch!(:repo).all()
end
