defmodule Sales.Processes.InquiryToOrderTest do
  use ExUnit.Case, async: true
  use EhosContract.ScenarioCase, process: Sales.Processes.InquiryToOrder
end
