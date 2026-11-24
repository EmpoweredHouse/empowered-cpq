defmodule KestrowSales.Repo.Migrations.AddOrderReferenceToKestrowSalesQuotes do
  @moduledoc "Field service's number of a handed-over quote's order, on the read model `:quotes`."

  use Ecto.Migration

  def change do
    alter table(:kestrow_sales_quotes) do
      add :order_reference, :text
    end
  end
end
