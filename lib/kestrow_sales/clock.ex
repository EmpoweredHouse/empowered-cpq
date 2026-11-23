defmodule KestrowSales.Clock do
  @moduledoc """
  The time, as a way out of the application (docs/elixir.md, "Behaviours"). In tests it is
  `KestrowSales.ClockMock`: a test that must say what time it is expects it there, a test on
  `DataCase` or `ConnCase` otherwise gets the real clock from `setup_mocks/1`, and any other test
  that reaches it, or a process that test did not start, stubs or allows it first.
  """

  use Boundary

  @doc "Now, in UTC."
  @callback now() :: DateTime.t()

  @doc "Today, in UTC."
  @callback today() :: Date.t()

  @impl_module Application.compile_env!(:kestrow_sales, [__MODULE__, :impl])

  @doc "The implementation `config/*.exs` chose."
  @spec current() :: module()
  def current, do: @impl_module
end

defmodule KestrowSales.ClockImpl do
  @moduledoc false
  @behaviour KestrowSales.Clock

  @impl true
  def now, do: DateTime.utc_now()

  @impl true
  def today, do: Date.utc_today()
end
