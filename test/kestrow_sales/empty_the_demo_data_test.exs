defmodule KestrowSales.EmptyTheDemoDataTest do
  # The migration takes the log's lock and alters its table, within the sandbox's transaction.
  use KestrowSales.DataCase, async: false

  import KestrowSalesWeb.Pages, only: [seeded: 0]

  alias KestrowSales.Repo

  @path "priv/repo/migrations/20261124211052_empty_the_demo_data.exs"
  @version 20_261_124_211_052
  @migration KestrowSales.Repo.Migrations.EmptyTheDemoData

  test "the migration empties every table but the migrations and EHOS's keys, and the log stays guarded" do
    seeded()

    Repo.query!(
      "INSERT INTO eh_os_contract_auth_keys (kid, jwk, fetched_at) VALUES ('k-1', '{}', now())"
    )

    migrations = count("schema_migrations")
    events = count("eh_os_contract_events")
    references = references()
    assert events > 0
    # The test database ran it already, at `mix test`: run it again here.
    Repo.query!("DELETE FROM schema_migrations WHERE version = $1", [@version])

    assert migrate() == :ok

    assert {tables_with_rows("public"), count("eh_os_contract_auth_keys"),
            count("schema_migrations")} ==
             {["eh_os_contract_auth_keys", "schema_migrations"], 1, migrations}

    assert trigger_enabled?("public")

    # The application works on the emptied tables: the story is recorded again, as it was at first.
    seeded()
    assert {count("eh_os_contract_events"), references()} == {events, references}
  end

  test "the migration empties the schema the search_path reaches the log in, and no other" do
    Repo.query!("INSERT INTO kestrow_sales_counters (name, last) VALUES ('quote_reference', 147)")

    for statement <- [
          "CREATE SCHEMA demo_wipe",
          "CREATE TABLE demo_wipe.schema_migrations (version bigint PRIMARY KEY, inserted_at timestamp(0))",
          "CREATE TABLE demo_wipe.eh_os_contract_auth_keys (kid text PRIMARY KEY)",
          "CREATE TABLE demo_wipe.eh_os_contract_events (n bigserial PRIMARY KEY)",
          "CREATE TRIGGER eh_os_contract_events_no_truncate BEFORE TRUNCATE ON demo_wipe.eh_os_contract_events EXECUTE FUNCTION public.eh_os_contract_events_refuse_change()",
          "INSERT INTO demo_wipe.eh_os_contract_auth_keys VALUES ('k-1')",
          "INSERT INTO demo_wipe.eh_os_contract_events DEFAULT VALUES",
          "INSERT INTO demo_wipe.eh_os_contract_events DEFAULT VALUES",
          # As production's DATABASE_SCHEMA does, for the rest of the sandbox's transaction.
          "SET LOCAL search_path TO demo_wipe"
        ],
        do: Repo.query!(statement)

    assert migrate() == :ok

    assert tables_with_rows("demo_wipe") == ["eh_os_contract_auth_keys", "schema_migrations"]
    assert trigger_enabled?("demo_wipe")
    # The identities restart, and public's tables are another schema's.
    assert Repo.query!("INSERT INTO demo_wipe.eh_os_contract_events DEFAULT VALUES RETURNING n").rows ==
             [[1]]

    assert Repo.query!("SELECT name, last FROM public.kestrow_sales_counters").rows == [
             ["quote_reference", 147]
           ]
  end

  test "a rollback past the migration stops there, so that it cannot empty the database twice" do
    load_migration()

    assert_raise Ecto.MigrationError, ~r/nothing gives it back/, fn ->
      Ecto.Migrator.down(Repo, @version, @migration, log: false, migration_lock: false)
    end

    assert Repo.query!("SELECT 1 FROM schema_migrations WHERE version = $1", [@version]).rows ==
             [[1]]
  end

  defp migrate do
    load_migration()
    # The sandbox has one connection, and the lock would hold it while the migration waits for it.
    Ecto.Migrator.up(Repo, @version, @migration, log: false, migration_lock: false)
  end

  defp load_migration do
    unless Code.ensure_loaded?(@migration), do: Code.require_file(@path)
  end

  defp references,
    do: Repo.query!("SELECT reference FROM kestrow_sales_quotes ORDER BY reference").rows

  defp count(table), do: Repo.query!("SELECT count(*) FROM #{table}").rows |> hd() |> hd()

  defp tables_with_rows(schema) do
    %{rows: rows} =
      Repo.query!("SELECT tablename FROM pg_tables WHERE schemaname = $1 ORDER BY tablename", [
        schema
      ])

    for [table] <- rows, count(~s("#{schema}"."#{table}")) > 0, do: table
  end

  defp trigger_enabled?(schema) do
    %{rows: [[enabled]]} =
      Repo.query!(
        """
        SELECT t.tgenabled FROM pg_trigger t
          JOIN pg_class c ON c.oid = t.tgrelid
          JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = $1 AND t.tgname = 'eh_os_contract_events_no_truncate'
        """,
        [schema]
      )

    enabled == "O"
  end
end
