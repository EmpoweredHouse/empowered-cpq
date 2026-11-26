defmodule KestrowSales.Clock do
  @moduledoc """
  The time, as a way out of the application (docs/elixir.md, "Behaviours"), and the one place
  that says which day it is in London, the business's time zone: a quote's validity, the day an
  inquiry arrived, a week of the dashboard are London's days. In tests it is
  `KestrowSales.ClockMock`: a test that must say what time it is expects it there, a test on
  `DataCase` or `ConnCase` otherwise gets the real clock from `setup_mocks/1`, and any other test
  that reaches it, or a process that test did not start, stubs or allows it first.
  """

  use Boundary

  # Kestrow's business runs on London's days, Greenwich time in winter and summer time from
  # March to October (the time zone database is `Tz`, `config/config.exs`).
  @zone "Europe/London"

  @doc "Now, in UTC."
  @callback now() :: DateTime.t()

  @doc "Today, in London."
  @callback today() :: Date.t()

  @impl_module Application.compile_env!(:kestrow_sales, [__MODULE__, :impl])

  @doc "The implementation `config/*.exs` chose."
  @spec current() :: module()
  def current, do: @impl_module

  @doc "The time zone business dates are in: `Europe/London`."
  @spec zone() :: String.t()
  def zone, do: @zone

  @doc "The day in London at the moment `at`: 23:30 UTC on 1 June 2027 is 2 June there."
  @spec date(DateTime.t()) :: Date.t()
  def date(%DateTime{} = at), do: at |> local() |> DateTime.to_date()

  @doc "The moment `at` on London's clocks: 23:30 UTC on 1 June 2027 is 00:30 BST on 2 June."
  @spec local(DateTime.t()) :: DateTime.t()
  def local(%DateTime{} = at), do: DateTime.shift_zone!(at, @zone)
end

defmodule KestrowSales.ClockImpl do
  @moduledoc false
  @behaviour KestrowSales.Clock

  # The time the log stamps events with: the real time, or the one `EhOsContract.Clock.at/2`
  # set in this process, so a command run inside it keeps that time.
  @impl true
  def now, do: EhOsContract.Clock.now()

  @impl true
  def today, do: KestrowSales.Clock.date(now())
end
