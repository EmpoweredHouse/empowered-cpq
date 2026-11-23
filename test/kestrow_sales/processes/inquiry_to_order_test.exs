defmodule KestrowSales.Processes.InquiryToOrderTest do
  use ExUnit.Case, async: true
  use EhOsContract.ScenarioCase, process: KestrowSales.Processes.InquiryToOrder
end
