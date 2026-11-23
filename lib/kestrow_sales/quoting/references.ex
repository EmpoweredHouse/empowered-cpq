defmodule KestrowSales.Quoting.References do
  @moduledoc """
  Gives each inquiry received its quote's reference, `KQ-` and the next number of a sequence:
  the host's value of `receive_inquiry`'s field `reference` (`EhOsContract.Supplier`), so the
  decision stays pure and copies it.

  The sequence is a row of `kestrow_sales_counters`, which this module alone reads and writes.
  The engine asks inside the transaction that appends the inquiry, so the row is locked until the
  inquiry is in the log, and two inquiries never get one number. The first number is
  configuration (`config :kestrow_sales, KestrowSales.Quoting.References, first: …`): the
  numbering Kestrow continues. A first number above the last one given moves the sequence up to
  it; it never moves down, so no reference is given twice. A number a refused inquiry took is not
  given again, so the sequence can have gaps.
  """

  @behaviour EhOsContract.Supplier

  alias EhOsContract.Supplier.Request

  @counter "quote_reference"

  @next """
  INSERT INTO kestrow_sales_counters AS counter (name, last) VALUES ($1, $2)
  ON CONFLICT (name) DO UPDATE SET last = GREATEST(counter.last + 1, EXCLUDED.last)
  RETURNING last
  """

  @impl true
  def supply(_actor, %Request{name: :receive_inquiry, fields: [:reference]}),
    do: {:ok, %{reference: next()}}

  @doc "The reference the quote numbered `number` has: `KQ-` and at least four digits."
  @spec reference(pos_integer()) :: String.t()
  def reference(number), do: "KQ-" <> String.pad_leading(Integer.to_string(number), 4, "0")

  defp next do
    first = Application.fetch_env!(:kestrow_sales, __MODULE__)[:first]
    %{rows: [[number]]} = EhOsContract.Config.fetch!(:repo).query!(@next, [@counter, first])
    reference(number)
  end
end
