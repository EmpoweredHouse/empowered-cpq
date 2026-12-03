defmodule KestrowSales.Quoting.Order do
  @moduledoc """
  The lines of the order an accepted quote becomes in field service, as the publication
  `order_handed_over` carries them: each line's product, configuration, quantity, components,
  qualifications and installation minutes, with the catalogue's labels as the evaluation recorded
  them, or the catalogue's own, or the id of what the catalogue no longer has. Pure: the quote's
  decision builds them from its state when the customer accepts.
  """

  alias KestrowSales.Catalog
  alias KestrowSales.Domain.Values.{ConfigurationChoice, OrderComponent, OrderLine, QuoteLine}

  @doc "The order's lines, from the quote's lines, in the quote's order."
  @spec lines([QuoteLine.t()]) :: [OrderLine.t()]
  def lines(quote_lines), do: Enum.map(quote_lines, &line/1)

  defp line(%{line_id: line_id, evaluation: evaluation}) do
    %OrderLine{
      line_id: line_id,
      product_label:
        evaluation.product_label || label(Catalog.family(evaluation.family), evaluation.family),
      configuration:
        Enum.map(
          evaluation.configuration,
          &%ConfigurationChoice{attribute: &1.attribute, value: &1.value}
        ),
      quantity: evaluation.quantity || 0,
      components: Enum.map(evaluation.components, &component/1),
      required_qualifications: evaluation.required_qualifications,
      install_minutes_per_unit: evaluation.install_minutes_per_unit || 0
    }
  end

  defp component(need) do
    %OrderComponent{
      sku: need.sku,
      label: need.label || label(Catalog.component(need.sku), need.sku),
      quantity: need.quantity,
      lead_days: need.lead_days
    }
  end

  # A quote priced under an older catalogue may name what this one no longer has: its id stands in.
  defp label(nil, id), do: id
  defp label(%{label: label}, _id), do: label
end
