import Config

config :ehos_contract, EhosContract.Testing, now: {KestrowSales.ClockMock, :now, []}
config :kestrow_sales, KestrowSales.Clock, impl: KestrowSales.ClockMock
config :kestrow_sales, KestrowSales.Access, impl: KestrowSales.AccessMock
config :kestrow_sales, KestrowSales.InquiryReader, impl: KestrowSales.InquiryReaderMock
config :kestrow_sales, KestrowSales.FieldService, impl: KestrowSales.FieldServiceMock
config :kestrow_sales, KestrowSales.People, impl: KestrowSales.PeopleMock
config :kestrow_sales, KestrowSalesWeb.Health, server: false
config :ehos_contract, subscriptions: :manual, bus: {EhosContract.Bus.Local, []}

config :ehos_contract_auth,
  issuer: "https://ehos.test",
  audience: "kestrow-sales/test",
  pin_keys: true,
  people_directory: EhosContract.Auth.People.Directory.Static

config :ehos_contract_auth, EhosContract.Auth.People.Directory.Static,
  people: [
    %{id: "u-ruth", email: "ruth.ellison@kestrow.example", name: "Ruth Ellison"},
    %{id: "u-tom", email: "tom.hadley@kestrow.example", name: "Tom Hadley"},
    %{id: "u-nameless", email: "nameless@kestrow.example"}
  ]

config :kestrow_sales, Oban, testing: :manual

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :kestrow_sales, KestrowSales.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "kestrow_sales_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2,
  port: String.to_integer(System.get_env("PGPORT", "5435"))

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :kestrow_sales, KestrowSalesWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "3kj6+M5RGH2UOdUzYf+RS3kIyuuVShe93NHJE5atzeewgTIbiC4Sj8/lM67SMU4e",
  server: false

# In test we don't send emails
config :kestrow_sales, KestrowSales.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
