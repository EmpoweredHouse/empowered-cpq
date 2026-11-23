defmodule KestrowSales.Repo.Migrations.AddStepsTimesToKestrowSalesQuotes do
  @moduledoc """
  What the pages print of each step on the read model `:quotes`: when the inquiry was read and by
  whom, the writer's role, when the site was confirmed, the estimate recorded and the order
  handed over, and the customer's note on a decline. All optional, so the release before this
  one survives it.
  """

  use Ecto.Migration

  def change do
    alter table(:kestrow_sales_quotes) do
      add :contact_role, :text
      add :read_at, :utc_datetime_usec
      add :read_by, :text
      add :site_confirmed_at, :utc_datetime_usec
      add :estimated_at, :utc_datetime_usec
      add :handed_over_at, :utc_datetime_usec
      add :decline_note, :text
    end
  end
end
