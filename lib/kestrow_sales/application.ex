defmodule KestrowSales.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  use Boundary, top_level?: true, deps: [KestrowSales, KestrowSalesWeb]
  @impl true
  def start(_type, _args) do
    # KestrowSales.LogRedaction: a crashed process's report keeps out what it held.
    KestrowSales.LogRedaction.install()
    # eh-os D-93: a trace of each request and query, sent where EHOS says, if it says.
    OpentelemetryBandit.setup(public_endpoint: true)
    OpentelemetryPhoenix.setup(adapter: :bandit)
    OpentelemetryEcto.setup([:kestrow_sales, :repo])

    children = [
      KestrowSalesWeb.Telemetry,
      KestrowSales.Repo,
      {Oban, Application.fetch_env!(:kestrow_sales, Oban)},
      KestrowSales.InMemoryBus,
      EhosContract,
      {EhosContract.Auth, Application.get_env(:kestrow_sales, EhosContract.Auth, [])},
      {KestrowSales.SignIn, Application.get_env(:kestrow_sales, EhosContract.Auth.SignIn, [])},
      {EhosContract.Auth.Development, [url: "http://localhost:4000"]},
      # Its own credential at EHOS, to read the people, where EHOS gives it one.
      workload(Application.get_env(:ehos_contract_auth, :workload)),
      KestrowSalesWeb.Health,
      {DNSCluster, query: Application.get_env(:kestrow_sales, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: KestrowSales.PubSub},
      # Start a worker by calling: KestrowSales.Worker.start_link(arg)
      # {KestrowSales.Worker, arg},
      # Start to serve requests, typically the last entry
      KestrowSalesWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: KestrowSales.Supervisor]
    Supervisor.start_link(Enum.reject(children, &is_nil/1), opts)
  end

  # Without it, development and tests read the people `people_directory` names instead.
  defp workload(nil), do: nil

  defp workload(_configured),
    do:
      {EhosContract.Auth.Workload,
       Application.get_env(:kestrow_sales, EhosContract.Auth.Workload, [])}

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    KestrowSalesWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
