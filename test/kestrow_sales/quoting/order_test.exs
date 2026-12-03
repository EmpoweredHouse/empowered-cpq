defmodule KestrowSales.Quoting.OrderTest do
  use ExUnit.Case, async: true

  alias KestrowSales.Quoting.Order

  test "a line with no quantity or minutes keeps none, so the order refuses it rather than sending 0" do
    line = %{
      line_id: "line-1",
      evaluation: %{
        quantity: nil,
        install_minutes_per_unit: nil,
        family: "doorset",
        product_label: "Doorset",
        configuration: [],
        components: [],
        required_qualifications: []
      }
    }

    assert [%{quantity: nil, install_minutes_per_unit: nil}] = Order.lines([line])
  end
end
