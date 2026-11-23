defmodule KestrowSales.Quoting.ReferencesTest do
  use ExUnit.Case, async: true

  alias KestrowSales.Quoting.References

  @config [first: 129, skip: [130, 131, 137]]

  test "the sequence starts at its first number, and goes on without the numbers it skips" do
    numbers = 0 |> Stream.iterate(&References.following(&1, @config)) |> Enum.slice(1, 5)

    assert numbers == [129, 132, 133, 134, 135]
  end

  test "a first number above the last one given moves the sequence up; one below does not move it" do
    assert {References.following(140, @config), References.following(140, first: 200)} ==
             {141, 200}
  end

  test "a reference is KQ- and at least four digits" do
    assert {References.reference(129), References.reference(12_345)} == {"KQ-0129", "KQ-12345"}
  end
end
