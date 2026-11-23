defmodule KestrowSales.DemoPipeline do
  @moduledoc """
  The Sales design's pipeline at 08:40 on 25 November, as the seed and the load through `/api`
  both leave it: each quote's reference, customer, status, route, total in pence and order
  number, from the catalogue. The numbers between the references are ones the sequence skips.
  """

  @doc "Each quote, by reference."
  @spec quotes() :: [{String.t(), String.t(), atom(), atom(), integer() | nil, String.t() | nil}]
  def quotes do
    [
      {"KQ-0129", "Holme Moss Developments", :handed_over, :auto, 1_819_656, "KO-0091"},
      {"KQ-0136", "Kelham Island Lofts", :sent, :engineer, 2_306_304, nil},
      {"KQ-0138", "Sefton Care Homes", :sent, :estimator, 503_255, nil},
      {"KQ-0140", "Wharfedale Schools Partnership", :sent, :auto, 1_137_285, nil},
      {"KQ-0142", "Brightside Regeneration Ltd", :sent, :estimator, 606_552, nil},
      {"KQ-0144", "Castlegate Retail Park", :in_review, :estimator, nil, nil},
      {"KQ-0145", "Ironbridge Logistics", :priced, :auto, 908_460, nil},
      {"KQ-0146", "Marlowe Street Medical Centre", :in_review, :estimator, nil, nil},
      {"KQ-0147", "Calder Vale Construction Ltd", :priced, :auto, 3_075_072, nil},
      {"KQ-0148", "Brindley & Hart Builders", :in_review, :estimator, nil, nil},
      {"KQ-0149", "Ashcombe Homes", :in_review, :engineer, nil, nil},
      {"KQ-0150", "Wolds Living Ltd", :priced, :auto, 1_061_466, nil},
      {"KQ-0151", "Trentside Schools Trust", :priced, :auto, 1_610_416, nil},
      {"KQ-0152", "Pennine Hotels Group", :in_review, :estimator, nil, nil}
    ]
  end
end
