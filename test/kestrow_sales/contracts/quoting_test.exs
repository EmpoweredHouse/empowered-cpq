defmodule KestrowSales.Contracts.QuotingTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction,
  # and a scenario of a query writes through the read model's table.
  use ExUnit.Case, async: false
  use EhosContract.ScenarioCase, contract: KestrowSales.Contracts.Quoting
end
