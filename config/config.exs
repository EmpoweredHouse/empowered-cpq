# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :kestrow_sales, KestrowSales.Clock, impl: KestrowSales.ClockImpl
# Kestrow works in London: business dates are London's (`KestrowSales.Clock`).
config :elixir, :time_zone_database, Tz.TimeZoneDatabase
config :kestrow_sales, KestrowSales.Seed, production_environments: ["production"]
config :kestrow_sales, KestrowSales.Access, impl: KestrowSales.AccessImpl
# The inquiry reader is Claude where `ANTHROPIC_API_KEY` is set (`config/runtime.exs`), and the
# phrase reader where it is not, or where Claude gives no reading (`KestrowSales.InquiryReaderLLM`).
config :kestrow_sales, KestrowSales.InquiryReader, impl: KestrowSales.InquiryReaderLLM
config :kestrow_sales, KestrowSales.People, impl: KestrowSales.PeopleImpl
config :kestrow_sales, KestrowSales.FieldService, impl: KestrowSales.FieldServiceImpl

# The first quote reference, KQ-0129, where Kestrow's numbering continues, and the numbers after it
# that Kestrow gave quotes this application does not hold: the demonstration's quotes then have
# the numbers the Sales design shows.
config :kestrow_sales, KestrowSales.Quoting.References,
  first: 129,
  skip: [130, 131, 132, 133, 134, 135, 137, 139, 141, 143]

config :logger, translator_inspect_opts: [limit: 0, printable_limit: 0]
config :opentelemetry, traces_exporter: :none
config :kestrow_sales, KestrowSalesWeb.Health, port: 4001

config :eh_os_contract,
  applications: [:kestrow_sales],
  repo: KestrowSales.Repo,
  authorizer: EhOsContract.Auth,
  supplier: KestrowSales.Quoting.References

config :kestrow_sales, Oban,
  engine: Oban.Engines.Basic,
  notifier: Oban.Notifiers.Postgres,
  queues: [default: 10, events: 10],
  lifeline: [rescue_after: {2, :hours}],
  pruner: [max_age: {1, :day}],
  repo: KestrowSales.Repo

config :kestrow_sales,
  ecto_repos: [KestrowSales.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :kestrow_sales, KestrowSalesWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: KestrowSalesWeb.ErrorHTML, json: KestrowSalesWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: KestrowSales.PubSub,
  live_view: [signing_salt: "t2btJERc"],
  http: [port: 4000, http_2_options: [enabled: false]]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :kestrow_sales, KestrowSales.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  kestrow_sales: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.0",
  kestrow_sales: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
