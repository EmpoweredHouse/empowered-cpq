defmodule DrainTest do
  @moduledoc """
  A test drains through `KestrowSales.DataCase.drain/1`, at the time `KestrowSales.Clock` gives
  (TESTING.md): a drain on the real clock fires the timers of a story fixed in the past.
  """

  use ExUnit.Case, async: true

  @helper "test/support/data_case.ex"

  test "no test drains the engine's queues but through drain/1" do
    files = Path.wildcard("test/**/*.{ex,exs}")
    # Run from elsewhere than the project's root, the glob finds nothing and checks nothing.
    assert @helper in files

    strays =
      for path <- files,
          path not in [@helper, Path.relative_to_cwd(__ENV__.file)],
          path |> File.read!() |> String.match?(~r/Testing\.drain\b/),
          do: path

    assert strays == [],
           "Drain with drain/1 (KestrowSales.DataCase), not EhOsContract.Testing.drain: " <>
             inspect(strays)
  end
end
