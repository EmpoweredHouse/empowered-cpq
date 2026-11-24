defmodule KestrowSales.Repo.Migrations.EmptyTheDemoData do
  @moduledoc """
  Empties the application's data, once, so that production can load the demonstration again after
  the London Build rehearsal of 24 November 2026 (ARCHITECTURE.md, "Decisions"): every table of
  the schema that holds the engine's log, in one statement, but `schema_migrations` and
  `eh_os_contract_auth_keys` (EHOS's public keys, which are not data). The log, the read models,
  the commands, the sessions, the Authorizer's record and Oban's jobs go; the identities and the
  quote references start again.

  Only a migration can do it: the log refuses `TRUNCATE` through a trigger that only the tables'
  owner may switch off, and the migrations run as that owner, before the release starts
  (docs/platform-issues.md names the gap). The trigger is on again once the tables are empty.
  The schema is the one the connection's `search_path` finds the log in, `DATABASE_SCHEMA` in
  production, as every migration here makes its tables there.

  Like every migration it runs once per database, so it empties a development database too, at its
  next `mix ecto.migrate`; `mix ecto.reset`, or `mix run priv/repo/seeds.exs`, fills it again.
  `down` refuses: what it empties is gone, and a rollback past it would leave it to run again.
  """

  use Ecto.Migration

  def up do
    execute("""
    DO $$
    DECLARE
      app_schema text;
      tables text;
    BEGIN
      -- Refuses when the search_path reaches no log.
      SELECT n.nspname INTO STRICT app_schema
        FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE c.oid = to_regclass('eh_os_contract_events');

      SELECT string_agg(format('%I.%I', schemaname, tablename), ', ' ORDER BY tablename)
        INTO STRICT tables
        FROM pg_tables
       WHERE schemaname = app_schema
         AND tablename NOT IN ('schema_migrations', 'eh_os_contract_auth_keys');

      EXECUTE format('ALTER TABLE %I.eh_os_contract_events DISABLE TRIGGER eh_os_contract_events_no_truncate', app_schema);
      EXECUTE 'TRUNCATE TABLE ' || tables || ' RESTART IDENTITY';
      EXECUTE format('ALTER TABLE %I.eh_os_contract_events ENABLE TRIGGER eh_os_contract_events_no_truncate', app_schema);
    END $$;
    """)
  end

  def down do
    raise Ecto.MigrationError,
      message:
        "20261124211052 emptied the application's data, and nothing gives it back: a rollback " <>
          "past it would leave it to empty the database again at the next migrate"
  end
end
