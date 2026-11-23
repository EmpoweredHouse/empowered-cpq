defmodule KestrowSales.InquiryReaderDownTest do
  use ExUnit.Case, async: true

  use Hammox.Protect,
    module: KestrowSales.InquiryReaderDown,
    behaviour: KestrowSales.InquiryReader

  test "never reaches the reader" do
    assert read("We need 12 FD60 double-leaf doorsets.", ~D[2026-11-25]) == {:error, :unavailable}
  end
end
