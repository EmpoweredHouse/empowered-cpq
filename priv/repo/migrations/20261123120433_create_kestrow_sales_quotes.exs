defmodule KestrowSales.Repo.Migrations.CreateKestrowSalesQuotes do
  @moduledoc """
  The table of read model `:quotes` of `KestrowSales.Contracts.Quoting`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:kestrow_sales_quotes, primary_key: false) do
      add :quote_id, :text, primary_key: true
      add :reference, :text, null: false
      add :status, :text, null: false
      add :channel, :text, null: false
      add :customer_name, :text, null: false
      add :raw_text, :text, null: false
      add :received_at, :utc_datetime_usec, null: false
      add :site_hint, :text
      add :needed_by, :date
      add :lines, :map, null: false
      add :questions_asked, {:array, :text}, null: false
      add :total, :bigint
      add :site_address, :text
      add :postcode, :text
      add :requested_from, :date
      add :requested_to, :date
      add :earliest_start, :date
      add :estimated_end, :date
      add :limited_by, :text
      add :qualified_installers, :bigint
      add :sent_at, :utc_datetime_usec
      add :valid_until, :date
      add :order_id, :text
      add :handover, :text, null: false
    end

    # The pipeline asks by status, the newest first.
    create index(:kestrow_sales_quotes, [:status, :received_at])
  end
end
