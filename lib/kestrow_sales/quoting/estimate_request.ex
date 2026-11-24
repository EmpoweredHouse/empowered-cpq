defmodule KestrowSales.Quoting.EstimateRequest do
  @moduledoc """
  What field service is asked for an installation estimate, from a quote's lines and site: the
  qualifications every line needs, the crew hours of all lines together, rounded up, the longest
  lead time of any component, the first day asked for, and the postcode. Pure: the page asks it
  from the quote it read (`KestrowSales.Quoting.estimate_installation/3`), and the quote's
  decision asks it again from its own state, to refuse an estimate asked for details that
  changed since.
  """

  alias KestrowSales.Contracts.Catalogue.DomainServices.Pricing
  alias KestrowSales.Domain.Values.Evaluation

  @typedoc "The request, as field service's query takes it."
  @type t :: %{
          required_qualifications: [String.t()],
          install_hours: non_neg_integer(),
          parts_lead_days: non_neg_integer(),
          requested_from: Date.t() | nil,
          postcode: String.t() | nil
        }

  @doc "The request for lines evaluated as `evaluations`, at `postcode`, from `requested_from`."
  @spec of([Evaluation.t()], String.t() | nil, Date.t() | nil) :: t()
  def of(evaluations, postcode, requested_from) do
    minutes =
      Enum.sum(Enum.map(evaluations, &((&1.install_minutes_per_unit || 0) * (&1.quantity || 0))))

    %{
      required_qualifications:
        evaluations |> Enum.flat_map(& &1.required_qualifications) |> Enum.uniq(),
      install_hours: Pricing.crew_hours(minutes),
      parts_lead_days:
        evaluations |> Enum.map(&(&1.parts_lead_days || 0)) |> Enum.max(fn -> 0 end),
      requested_from: requested_from,
      postcode: postcode
    }
  end
end
