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
  Every name EHOS holds, as a map from each person's id to their name, for someone who works the
  pipeline (`kestrow-sales.pipeline`): who acted on the quotes a page shows. A person EHOS holds
  no name for is not in it; the page shows the role instead. It reads every page of EHOS's people
  (`EhOsContract.Auth.People.all/1`), so a page asks it once, not on each render; for the person
  signed in alone, `EhOsContract.Auth.People.directory().get/1` reads one.

  `{:error, :missing_capability}` to anyone else, and EHOS's reason when it does not answer:
  `:not_agreed` until someone who manages people agrees, `:too_many` past 10,000 people.
  """
  @spec names(Actor.t()) :: {:ok, %{String.t() => String.t()}} | {:error, term()}
  def names(%Actor{} = actor) do
    with :ok <- may_read(actor),
         {:ok, people} <- People.all(),
         do: {:ok, for(%{id: id, name: name} <- people, name != nil, into: %{}, do: {id, name})}
  end

  defp may_read(actor) do
    if MapSet.member?(actor.capabilities, "kestrow-sales.pipeline"),
      do: :ok,
      else: {:error, :missing_capability}
  end
end
