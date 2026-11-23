defmodule KestrowSales.People do
  @moduledoc """
  The names of the company's people, for the pages: a credential EHOS issues names a person by an
  id alone, and EHOS keeps their name (`EhOsContract.Auth.People`, `needs.people: read` in
  `ehos.yaml`). In development and tests the directory `config` names answers instead
  (`EhOsContract.Auth.People.Directory.Static`). docs/people.md says more.
  """

  alias EhOsContract.Actor
  alias EhOsContract.Auth.People

  @doc """
  Every name EHOS holds, as a map from each person's id to their name, for the person `actor`
  to read: who is signed in, and who acted on a quote. A person EHOS holds no name for is not in
  it; the page shows the role instead. `{:error, reason}` when EHOS does not answer the people
  (`EhOsContract.Auth.People`'s reasons, `:not_agreed` until someone who manages people agrees).
  """
  @spec names(Actor.t()) :: {:ok, %{String.t() => String.t()}} | {:error, term()}
  def names(%Actor{}), do: names(People.directory(), nil, %{})

  defp names(directory, after_id, names) do
    with {:ok, %{people: people, next: next}} <- directory.list(page(after_id)) do
      names = for %{id: id, name: name} <- people, name != nil, into: names, do: {id, name}
      if next, do: names(directory, next, names), else: {:ok, names}
    end
  end

  defp page(nil), do: []
  defp page(after_id), do: [after: after_id]
end
