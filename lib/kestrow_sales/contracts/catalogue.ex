defmodule KestrowSales.Contracts.Catalogue do
  @moduledoc """
  How the catalogue prices: a line's price from its components and its labour, the labour's part
  of it, and the crew hours an installation is booked in. The product range itself, its attributes, components and
  rules, is `priv/catalog/doorsets.json` (`KestrowSales.Catalog`), which no command changes. The
  numbers below are as fictional as the file's.
  """

  use EhOsContract.Contract,
    domain: KestrowSales.Domain,
    context: :catalog,
    id: "kestrow-sales.catalogue"

  domain_service :pricing, "Pricing" do
    function :line_price,
             "The price of a line: its components at list price, plus labour, plus the margin" do
      argument :component_cost, :money, label: "The components of one unit, at list price"
      argument :install_minutes, :integer, label: "The labour of one unit, in minutes"
      argument :quantity, :integer
      returns :money

      rule :list_price_labour_and_margin,
           "Labour costs £52 an hour, the margin is 28% of components and labour, and there is no discount",
           examples: [{[10_000, 60, 1], 19_456}, {[10_000, 60, 3], 58_368}, {[0, 0, 5], 0}]

      rule :rounded_to_the_penny,
           "A unit's price is rounded to the nearest penny before it is multiplied",
           examples: [{[1, 1, 1], 112}, {[1, 1, 10], 1_120}]
    end

    function :labour_cost, "The labour of a line, at the labour rate, without the margin" do
      argument :install_minutes, :integer, label: "The labour of one unit, in minutes"
      argument :quantity, :integer
      returns :money

      rule :at_the_labour_rate,
           "Labour costs £52 an hour, counted for the whole line and rounded to the penny",
           examples: [{[480, 12], 499_200}, {[395, 1], 34_233}, {[0, 5], 0}]
    end

    function :crew_hours, "The crew hours an installation is booked in" do
      argument :install_minutes, :integer, label: "The installation's time, in minutes"
      returns :integer

      rule :whole_hours_rounded_up, "Crew time is booked in whole hours, rounded up",
        examples: [{[0], 0}, {[60], 1}, {[61], 2}]
    end
  end
end
