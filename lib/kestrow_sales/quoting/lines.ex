defmodule KestrowSales.Quoting.Lines do
  @moduledoc """
  A quote's lines as its decision and its read model both keep them: a line as a check gave it,
  put in place of the line of its id or after the others, and one line changed among them. One
  copy, so the decision (`KestrowSales.Quoting.Quote`) and the pages' rows
  (`KestrowSales.Quoting.Quotes`) never keep a line two ways.
  """

  alias KestrowSales.Domain.Values.QuoteLine

  @doc "The line a check of the rules gave (`line_evaluated`, `line_corrected`), checked."
  @spec checked(%{line_id: String.t(), fields: list(), evaluation: struct()}) :: QuoteLine.t()
  def checked(event) do
    %QuoteLine{
      line_id: event.line_id,
      fields: event.fields,
      evaluation: event.evaluation,
      progress: :checked
    }
  end

  @doc """
  `line` in place of the line of its id, or after the others; `keep` takes what the line it
  replaces keeps through a check (none by default).
  """
  @spec put([QuoteLine.t()], QuoteLine.t(), (QuoteLine.t(), QuoteLine.t() -> QuoteLine.t())) ::
          [QuoteLine.t()]
  def put(lines, line, keep \\ fn _before, line -> line end) do
    case Enum.find_index(lines, &(&1.line_id == line.line_id)) do
      nil -> List.insert_at(lines, -1, line)
      index -> List.update_at(lines, index, &keep.(&1, line))
    end
  end

  @doc "The lines, with the line `line_id` changed by `change`."
  @spec change([QuoteLine.t()], String.t(), (QuoteLine.t() -> QuoteLine.t())) :: [QuoteLine.t()]
  def change(lines, line_id, change) do
    Enum.map(lines, fn
      %QuoteLine{line_id: ^line_id} = line -> change.(line)
      line -> line
    end)
  end
end
