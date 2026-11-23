defmodule KestrowSales.Repo.Migrations.CreateKestrowSalesPeople do
  @moduledoc "The read model `people` (`KestrowSales.People.Names`): each person's last name given."

  use Ecto.Migration

  def change do
    create table(:kestrow_sales_people, primary_key: false) do
      add :person_id, :text, primary_key: true
      add :full_name, :text, null: false
    end
  end
end
