defmodule KestrowSales.Catalog.Pricing do
  @moduledoc """
  The catalogue contract's pricing, with the labour rate and the margin of
  `KestrowSales.Catalog`. Called through `KestrowSales.Contracts.Catalogue.DomainServices.Pricing`,
  which holds its arguments and its result to their types.
  """

  use KestrowSales.Contracts.Catalogue, domain_service: :pricing

  alias KestrowSales.Catalog

  @impl true
  def line_price(component_cost, install_minutes, quantity) do
    catalog = Catalog.current()
    # Pence, times 60 minutes, times 100 percent: whole numbers until the one rounding.
    unit = component_cost * 60 + install_minutes * catalog.labour_pence_per_hour
    divisor = 60 * 100
    rounded(unit * (100 + catalog.margin_percent), divisor) * quantity
  end

  @impl true
  def labour_cost(install_minutes, quantity),
    do: rounded(install_minutes * quantity * Catalog.current().labour_pence_per_hour, 60)

  @impl true
  def crew_hours(install_minutes), do: div(install_minutes + 59, 60)

  defp rounded(numerator, divisor), do: div(numerator * 2 + divisor, divisor * 2)
end
