defmodule KestrowSales.Quoting.OrderTest do
  use ExUnit.Case, async: true

  import KestrowSales.Factories

  alias KestrowSales.Catalog
  alias KestrowSales.Domain.Values.{OrderComponent, OrderLine}
  alias KestrowSales.Quoting.Order

  test "a line with no quantity or minutes keeps none, rather than 0" do
    line = build(:quote_line)

    line = %{
      line
      | evaluation: %{line.evaluation | quantity: nil, install_minutes_per_unit: nil}
    }

    assert Order.lines([line]) == [
             %OrderLine{
               line_id: "line-1",
               product_label: Catalog.family("doorset").label,
               configuration: [],
               quantity: nil,
               components: [
                 %OrderComponent{
                   sku: "DS-SEAL-INT",
                   label: Catalog.component("DS-SEAL-INT").label,
                   quantity: 2,
                   lead_days: 7
                 }
               ],
               required_qualifications: ["fire_door_installer"],
               install_minutes_per_unit: nil
             }
           ]
  end
end
