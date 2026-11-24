defmodule KestrowSales.Repo.Migrations.CreateKestrowSalesCounters do
  @moduledoc """
  The application's own counters, one row each: the last quote reference given
  (`KestrowSales.Quoting.References`). Not the engine's: nothing in the log reads it.
  """

  use Ecto.Migration

  def change do
    create table(:kestrow_sales_counters, primary_key: false) do
      add :name, :text, primary_key: true
      add :last, :bigint, null: false
    end
  end
end
