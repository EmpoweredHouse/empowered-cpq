defmodule KestrowSales.People do
  @moduledoc """
  The names of the company's people, for the pages: a credential EHOS issues names a person by an
  id alone, and EHOS keeps their name (`EhosContract.Auth.People`, `needs.people: read` in
  `ehos.yaml`). A way out of the application (docs/elixir.md, "Behaviours"): in tests it is
  `KestrowSales.PeopleMock`, which answers as `KestrowSales.PeopleImpl` over the people
  `config/test.exs` lists until a test expects it to answer otherwise, `{:error, :not_agreed}`
  as EHOS does before someone who manages people agrees. docs/people.md says more.
  """

  alias EhosContract.Actor

  @doc """
  Every name EHOS holds, as a map from each person's id to their name, for someone who works the
  pipeline (`kestrow-sales.pipeline`): who acted on the quotes a page shows. A person EHOS holds
  no name for is not in it; the page shows the role instead. It reads every page of EHOS's people,
  so a page asks it once, not on each render; for the person signed in alone,
  `EhosContract.Auth.People.directory().get/1` reads one.

  `{:error, :missing_capability}` to anyone else, and EHOS's reason when it does not answer:
  `:not_agreed` until someone who manages people agrees, `:too_many` past 10,000 people.
  """
  # The actor as a struct alone: `Actor.t()` types `scopes` as a map with at least one entry, which
  # an actor with no scoped capability does not have, and Hammox holds the call to it.
  @callback names(%Actor{}) :: {:ok, %{String.t() => String.t()}} | {:error, term()}

  @impl_module Application.compile_env!(:kestrow_sales, [__MODULE__, :impl])

  @doc "The implementation `config/*.exs` chose."
  @spec current() :: module()
  def current, do: @impl_module

  @doc "The names, as the chosen implementation answers them (`c:names/1`)."
  @spec names(Actor.t()) :: {:ok, %{String.t() => String.t()}} | {:error, term()}
  def names(%Actor{} = actor), do: current().names(actor)
end

defmodule KestrowSales.PeopleImpl do
  @moduledoc false
  @behaviour KestrowSales.People

  alias EhosContract.Actor
  alias EhosContract.Auth.People

  @impl true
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
