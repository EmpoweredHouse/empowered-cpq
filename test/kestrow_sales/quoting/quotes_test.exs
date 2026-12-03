defmodule KestrowSales.Quoting.QuotesTest do
  use KestrowSales.DataCase, async: true

  test "the read models' tables fit their contracts" do
    EhosContract.Testing.assert_read_model_tables()
  end
end
