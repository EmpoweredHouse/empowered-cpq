defmodule KestrowSales.AssistantTest do
  @moduledoc """
  What an AI assistant sees of the application, as the domain and the contracts decide it
  (`EhosContract.Assistant`). Opening a capability is a widening a promotion's review shows, so
  a change to what is open changes this test too.
  """

  use ExUnit.Case, async: true

  alias EhosContract.Assistant.Document

  setup_all do
    document =
      Document.build(EhosContract.Registry.contracts(), EhosContract.Registry.processes())

    %{capabilities: document["capabilities"]}
  end

  test "an assistant finds only receiving an inquiry, and the person confirms it",
       %{capabilities: capabilities} do
    assert Enum.map(capabilities, &{&1["capability"], &1["exposure"], &1["confirm"]}) == [
             {"kestrow-sales.receive_inquiry", "listed", true}
           ]
  end

  test "the pipeline and a quote's detail stay hidden, with their customers and prices",
       %{capabilities: capabilities} do
    open = Enum.map(capabilities, & &1["name"])

    refute "pipeline" in open
    refute "quote_detail" in open
  end

  test "every open capability tells the assistant when to use it", %{capabilities: capabilities} do
    assert Enum.all?(capabilities, &(is_binary(&1["guidance"]) and &1["guidance"] != ""))
  end
end
