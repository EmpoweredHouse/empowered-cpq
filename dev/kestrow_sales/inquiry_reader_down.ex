defmodule KestrowSales.InquiryReaderDown do
  @moduledoc """
  The inquiry reader when it cannot be reached, for development: every reading answers
  `{:error, :unavailable}`, so an inquiry waits unread, the effect `read_inquiry` records the
  reader's outage, and an estimator can fill the inquiry by hand. `KESTROW_READER=down` chooses
  it (`config/dev.exs`). Compiled in development and tests alone (`elixirc_paths/1` in
  `mix.exs`), so no release holds it.
  """

  @behaviour KestrowSales.InquiryReader

  @impl true
  def read(_text, _received_on), do: {:error, :unavailable}
end
