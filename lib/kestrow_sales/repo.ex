defmodule KestrowSales.Repo do
  use Ecto.Repo,
    otp_app: :kestrow_sales,
    adapter: Ecto.Adapters.Postgres

  use Boundary
end
