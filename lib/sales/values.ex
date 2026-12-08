defmodule Sales.Values.Money do
  @moduledoc "Holds every amount the contracts carry to the domain's `money` invariants."
  use Sales.Domain, value: :money

  @impl true
  def not_negative(amount), do: amount >= 0
end

defmodule Sales.Values.Confidence do
  @moduledoc "Holds every confidence the contracts carry to the domain's `confidence` invariants."
  use Sales.Domain, value: :confidence

  @impl true
  def a_percentage(confidence), do: confidence in 0..100
end

defmodule Sales.Values.Code do
  @moduledoc "Holds every code of the catalogue the contracts carry to the domain's `code` invariants."
  use Sales.Domain, value: :code

  @impl true
  def one_word(code), do: String.match?(code, ~r/\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z/)
end
