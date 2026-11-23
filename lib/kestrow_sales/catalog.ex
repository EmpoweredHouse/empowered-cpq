defmodule KestrowSales.Catalog do
  @moduledoc """
  Kestrow's product range: `priv/catalog/doorsets.json`, its families, their attributes and
  options, the components each option and rule brings, and the rules. Every number in it is
  fictional.

  The file is read and checked when this module compiles (`KestrowSales.Catalog.Loader`), and
  held as a constant. So a decision of a contract that reads it stays pure, reading nothing a
  later replay would see differently, and a broken catalogue fails the build. Nothing changes it
  but a new release: never a command.
  """

  @path Path.expand("../../priv/catalog/doorsets.json", __DIR__)
  @external_resource @path
  @catalog KestrowSales.Catalog.Loader.load!(@path)

  @typedoc "The catalogue, as `KestrowSales.Catalog.Loader` reads it."
  @type t :: map()

  @doc "The catalogue."
  @spec current() :: t()
  def current, do: @catalog

  @doc "Its version, which every evaluation of a line names."
  @spec version() :: String.t()
  def version, do: @catalog.version

  @doc "The product family `id`, or `nil` when the catalogue has none by that id."
  @spec family(String.t()) :: map() | nil
  def family(id), do: Map.get(@catalog.families, id)

  @doc "The component `sku`, or `nil` when the catalogue has none by that sku."
  @spec component(String.t()) :: map() | nil
  def component(sku), do: Map.get(@catalog.components, sku)

  @doc """
  The fields a line of the family `id` has: its quantity, then its attributes, by id. None for a
  family the catalogue does not have, so nothing of such a line can be corrected.
  """
  @spec fields(String.t()) :: [String.t()]
  def fields(id) do
    case family(id) do
      nil -> []
      family -> ["quantity" | Enum.map(family.attributes, & &1.id)]
    end
  end

  @doc "The rule `id` of the family `family`, or `nil`."
  @spec rule(String.t(), String.t()) :: map() | nil
  def rule(family, id), do: Enum.find(family(family).rules, &(&1.id == id))
end
