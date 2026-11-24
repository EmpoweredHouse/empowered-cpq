defmodule KestrowSalesWeb.Catalogue do
  @moduledoc """
  What the pages show of `KestrowSales.Catalog`: the labels of attributes, options and
  components, a rule by its id, and the attribute a reason is about. A quote priced under an
  older catalogue may name what this one no longer has: its id stands in for a label.
  """

  alias KestrowSales.Catalog

  @family "doorset"

  @doc "The doorset family's attributes, in the catalogue's order."
  @spec attributes() :: [map()]
  def attributes, do: Catalog.family(@family).attributes

  @doc "The attribute `id`, or `nil`."
  @spec attribute(String.t()) :: map() | nil
  def attribute(id), do: Enum.find(attributes(), &(&1.id == id))

  @doc "The rule `id` of the doorset family, or `nil`."
  @spec rule(String.t() | nil) :: map() | nil
  def rule(nil), do: nil
  def rule(id), do: Enum.find(Catalog.family(@family).rules, &(&1.id == id))

  @doc "The doorset family's rules."
  @spec rules() :: [map()]
  def rules, do: Catalog.family(@family).rules

  @doc "The label of an option of `attribute`, or the value itself."
  @spec option(String.t(), String.t() | nil) :: String.t()
  def option(_attribute, nil), do: ""

  def option(attribute, value) do
    with %{options: [_ | _] = options} <- attribute(attribute),
         %{label: label} <- Enum.find(options, &(&1.id == value)) do
      label
    else
      _no_label -> value
    end
  end

  @doc "The question the catalogue asks of `attribute`, the quantity's included."
  @spec question(String.t()) :: String.t() | nil
  def question("quantity"), do: Catalog.current().quantity.question

  def question(attribute) do
    case attribute(attribute) do
      %{question: question} -> question
      nil -> nil
    end
  end

  @doc "A component's label, or its SKU."
  @spec component(String.t()) :: String.t()
  def component(sku) do
    case Catalog.component(sku) do
      %{label: label} -> label
      nil -> sku
    end
  end

  @doc "The catalogue's numbers: version, labour rate, margin, the least confidence."
  @spec terms() :: map()
  def terms do
    catalog = Catalog.current()

    %{
      version: catalog.version,
      labour_pence_per_hour: catalog.labour_pence_per_hour,
      margin_percent: catalog.margin_percent,
      min_confidence: catalog.min_confidence
    }
  end

  @doc """
  The attribute a reason is about: its own, or, for a rule that excludes a combination, the
  last attribute the rule names (the glass, of a fire door with standard glass).
  """
  @spec reason_attribute(map()) :: String.t() | nil
  def reason_attribute(%{attribute: attribute}) when is_binary(attribute), do: attribute

  def reason_attribute(%{rule: rule}) do
    case rule(rule) do
      %{attribute: attribute} when is_binary(attribute) -> attribute
      %{when: conditions} -> conditions |> Map.keys() |> Enum.sort() |> List.last()
      nil -> nil
    end
  end
end
