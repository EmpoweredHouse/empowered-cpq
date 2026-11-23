defmodule KestrowSales.People do
  @moduledoc """
  People for the pages: the names of the ids EHOS's credentials carry
  (`KestrowSales.Contracts.People`), as the person signed in may read them.
  """

  alias EhOsContract.Actor
  alias KestrowSales.Contracts.People

  @doc """
  Every name given, as a map from each person's id to their name: what a page needs to name the
  person signed in and whoever acted on a quote. An id nobody named is not in it.
  """
  @spec names(Actor.t()) :: {:ok, %{String.t() => String.t()}} | {:error, term()}
  def names(%Actor{} = actor) do
    with {:ok, rows} <- EhOsContract.query(People, %People.Queries.People{}, actor: actor),
         do: {:ok, Map.new(rows, &{&1.person_id, &1.full_name})}
  end
end
