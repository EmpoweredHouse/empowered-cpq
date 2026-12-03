defmodule KestrowSales.MixProject do
  use Mix.Project

  def project do
    [
      app: :kestrow_sales,
      version: "0.1.0",
      elixir: "~> 1.17",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      compilers: [:boundary, :phoenix_live_view] ++ Mix.compilers() ++ [:ehos_contract],
      listeners: [Phoenix.CodeReloader],
      releases: [kestrow_sales: [applications: [opentelemetry: :temporary]]]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {KestrowSales.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Specifies which paths to compile per environment.
  # `dev/` holds what stands in for another system where it cannot be reached, as field service
  # in development, and the tools a developer runs from a shell, as the demonstration's load:
  # compiled there and in tests, never in a release.
  defp elixirc_paths(:test), do: ["lib", "dev", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "dev"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:ehos_bus, "~> 0.1.0",
       github: "EmpoweredHouse/ehos-tools",
       sparse: "packages/ehos_bus",
       ref: "4b0f14aeb613dc1cdf62170096e425bfb59f377e"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:hammox, "~> 1.0", only: :test},
      {:ex_machina, "~> 2.8", only: :test},
      {:ehos_design, "~> 0.6.0",
       github: "EmpoweredHouse/ehos-tools",
       sparse: "packages/ehos_design",
       ref: "517ac921fd7f12c0bff5f55ddfd80d6fe7fea5dc"},
      {:opentelemetry_exporter, "~> 1.11"},
      {:opentelemetry, "~> 1.7"},
      {:opentelemetry_api, "~> 1.5"},
      {:opentelemetry_bandit, "~> 0.3.0"},
      {:opentelemetry_phoenix, "~> 2.0"},
      {:opentelemetry_ecto, "~> 1.2"},
      {:logger_json, "~> 7.0"},
      {:boundary, "~> 0.12", runtime: false},
      {:ehos_contract_auth, "~> 0.21.0",
       github: "EmpoweredHouse/ehos_contract",
       sparse: "packages/ehos_contract_auth",
       ref: "49fc60a048cbb48779c08ce61452a46178d03161"},
      {:ehos_contract, "~> 0.21.0",
       github: "EmpoweredHouse/ehos_contract",
       sparse: "packages/ehos_contract",
       ref: "49fc60a048cbb48779c08ce61452a46178d03161",
       override: true},
      {:oban, "~> 2.20"},
      {:ehos_app, "== 0.44.0",
       github: "EmpoweredHouse/ehos-tools",
       sparse: "packages/ehos_app",
       ref: "8a8058d0bdaff631ebeae686e5fc27bd438e4f9d",
       only: :dev,
       runtime: false},
      {:igniter, "~> 0.6", only: [:dev, :test]},
      {:phoenix, "~> 1.8.14"},
      {:phoenix_ecto, "~> 4.5"},
      {:ecto_sql, "~> 3.13"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:phoenix_live_view, "~> 1.2.0"},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:phoenix_live_dashboard, "~> 0.8.3"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.5", runtime: Mix.env() == :dev},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      {:daisyui,
       github: "saadeghi/daisyui",
       tag: "v5.5.20",
       sparse: "packages/bundle",
       app: false,
       compile: false,
       depth: 1},
      {:swoosh, "~> 1.16"},
      {:req, "~> 0.5"},
      # The IANA time zone data, compiled in: London is the business's time zone.
      {:tz, "~> 0.28"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dns_cluster, "~> 0.2.0"},
      {:bandit, "~> 1.5"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: [
        "deps.get",
        "cmd docker compose up --detach --wait",
        "ecto.setup",
        "assets.setup",
        "assets.build"
      ],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["compile", "tailwind kestrow_sales", "esbuild kestrow_sales"],
      "assets.deploy": [
        "tailwind kestrow_sales --minify",
        "esbuild kestrow_sales --minify",
        "phx.digest"
      ],
      precommit: [
        &hex_audit/1,
        "compile --warnings-as-errors",
        "deps.unlock --unused",
        "format",
        "test --warnings-as-errors",
        "ehos_contract.check",
        "ehos_contract.schema --check",
        "credo"
      ]
    ]
  end

  # `mix hex.audit`, first in `precommit`, as a process of its own: run as a task of the alias,
  # it is not found after `compile`, and a finding does not stop the steps after it. Hex before
  # 2.6 passed an audit whose registry fetch failed, without checking the package, and before 2.5
  # audited retirements alone. The environment is passed on, since `preferred_envs` sets the
  # alias's but does not export it.
  defp hex_audit(_args) do
    Application.load(:hex)
    hex = to_string(Application.spec(:hex, :vsn) || "0.0.0")

    if Version.match?(hex, "< 2.6.0") do
      Mix.raise(
        "mix hex.audit needs Hex 2.6.0 or later, and this is #{hex}: run mix local.hex --force"
      )
    end

    case Mix.shell().cmd("mix hex.audit", env: [{"MIX_ENV", to_string(Mix.env())}]) do
      0 ->
        :ok

      status ->
        Mix.raise("mix hex.audit exited with #{status}: see TESTING.md, Dependency advisories",
          exit_status: status
        )
    end
  end
end
