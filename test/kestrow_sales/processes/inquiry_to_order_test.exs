defmodule KestrowSales.Processes.InquiryToOrderTest do
  use ExUnit.Case, async: true
  use EhosContract.ScenarioCase, process: KestrowSales.Processes.InquiryToOrder
end
