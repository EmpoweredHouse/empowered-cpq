defmodule KestrowSales.DemoPipeline do
  @moduledoc """
  The Sales design's pipeline at 08:40 on 25 November, as the seed and the load through `/api`
  both leave it, without Calder Vale's quote, which the demonstration types: each quote's
  reference, customer, status, route and total in pence, from the catalogue. The
  numbers between the references are ones the sequence skips.
  """

  @doc "Each quote, by reference."
  @spec quotes() :: [{String.t(), String.t(), atom(), atom(), integer() | nil}]
  def quotes do
    [
      {"KQ-0129", "Holme Moss Developments", :handed_over, :auto, 1_819_656},
      {"KQ-0136", "Kelham Island Lofts", :sent, :engineer, 2_306_304},
      {"KQ-0138", "Sefton Care Homes", :sent, :estimator, 503_255},
      {"KQ-0140", "Wharfedale Schools Partnership", :sent, :auto, 1_137_285},
      {"KQ-0142", "Brightside Regeneration Ltd", :sent, :estimator, 606_552},
      {"KQ-0144", "Castlegate Retail Park", :in_review, :estimator, nil},
      {"KQ-0145", "Ironbridge Logistics", :priced, :auto, 908_460},
      {"KQ-0146", "Marlowe Street Medical Centre", :in_review, :estimator, nil},
      {"KQ-0147", "Brindley & Hart Builders", :in_review, :estimator, nil},
      {"KQ-0148", "Ashcombe Homes", :in_review, :engineer, nil},
      {"KQ-0149", "Wolds Living Ltd", :priced, :auto, 1_061_466},
      {"KQ-0150", "Trentside Schools Trust", :priced, :auto, 1_610_416},
      {"KQ-0151", "Pennine Hotels Group", :in_review, :estimator, nil}
    ]
  end
end
