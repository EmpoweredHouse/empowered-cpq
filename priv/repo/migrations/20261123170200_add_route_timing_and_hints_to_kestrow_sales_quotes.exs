defmodule KestrowSales.Repo.Migrations.AddRouteTimingAndHintsToKestrowSalesQuotes do
  @moduledoc """
  What the pipeline and the dashboard read on the read model `:quotes`: the route, when a quote
  was first priced, first asked about and answered, and what the inquiry says of the window and
  who wrote it. All optional, so the release before this one survives it.
  """

  use Ecto.Migration

  def change do
    alter table(:kestrow_sales_quotes) do
      add :requested_from_hint, :date
      add :requested_to_hint, :date
      add :contact_name, :text
      add :route, :text
      add :priced_at, :utc_datetime_usec
      add :information_requested_at, :utc_datetime_usec
      add :answered_at, :utc_datetime_usec
    end
  end
end
