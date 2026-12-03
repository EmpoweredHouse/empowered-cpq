defmodule KestrowSales.Quoting.References do
  @moduledoc """
  Gives each inquiry received its quote's reference, `KQ-` and the next number of a sequence:
  the host's value of `receive_inquiry`'s field `reference` (`EhosContract.Supplier`), so the
  decision stays pure and copies it.

  The sequence is a row of `kestrow_sales_counters`, which this module alone reads and writes.
  The engine asks inside the transaction that appends the inquiry, and the row is locked until the
  inquiry is in the log, so two inquiries never get one number. Its configuration
  (`config :kestrow_sales, KestrowSales.Quoting.References`) is the numbering Kestrow continues:
  `first`, the first number, and `skip`, numbers after it Kestrow gave quotes this application
  does not hold. A first number above the last one given moves the sequence up to it; it never
  moves down, so no reference is given twice. A number a refused inquiry took is not given again,
  so the sequence can have gaps.
  """

  @behaviour EhosContract.Supplier

  alias EhosContract.Supplier.Request

  @counter "quote_reference"

  @started "INSERT INTO kestrow_sales_counters (name, last) VALUES ($1, 0) ON CONFLICT DO NOTHING"
  @last "SELECT last FROM kestrow_sales_counters WHERE name = $1 FOR UPDATE"
  @taken "UPDATE kestrow_sales_counters SET last = $2 WHERE name = $1"

  @impl true
  def supply(_actor, %Request{name: :receive_inquiry, fields: [:reference]}),
    do: {:ok, %{reference: next()}}

  @doc "The reference the quote numbered `number` has: `KQ-` and at least four digits."
  @spec reference(pos_integer()) :: String.t()
  def reference(number), do: "KQ-" <> String.pad_leading(Integer.to_string(number), 4, "0")

  @doc """
  The number the sequence gives after `last` (0 before the first) under `config`: the next one,
  or `first` when that is higher, without the numbers `skip` names.
  """
  @spec following(non_neg_integer(), keyword()) :: pos_integer()
  def following(last, config) do
    number = max(last + 1, Keyword.fetch!(config, :first))

    if number in Keyword.get(config, :skip, []),
      do: following(number, config),
      else: number
  end

  defp next do
    config = Application.fetch_env!(:kestrow_sales, __MODULE__)
    repo = EhosContract.Config.fetch!(:repo)
    repo.query!(@started, [@counter])
    %{rows: [[last]]} = repo.query!(@last, [@counter])
    number = following(last, config)
    repo.query!(@taken, [@counter, number])
    reference(number)
  end
end
