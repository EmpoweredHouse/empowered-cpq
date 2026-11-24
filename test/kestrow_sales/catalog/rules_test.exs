defmodule KestrowSales.Catalog.RulesTest do
  use ExUnit.Case, async: true

  import KestrowSales.Factories

  alias KestrowSales.Catalog.Rules
  alias KestrowSales.Domain.Values.Reason

  @fd60_double [
    {"quantity", "12"},
    {"fire_rating", "FD60"},
    {"leaves", "double"},
    {"width_mm", "1800"},
    {"glazing", "vision_panel"},
    {"hardware", "panic_bar"}
  ]

  describe "a line every attribute of which is given" do
    test "is priced from its components, labour and margin" do
      evaluation = evaluate(@fd60_double)

      assert evaluation.reasons == []
      assert evaluation.quantity == 12
      assert evaluation.unit_price * 12 == evaluation.line_price
      assert evaluation.parts_lead_days == 21
      assert evaluation.required_qualifications == ["fire_door_installer"]
    end

    # KQ-0147 of the design: £1,586.00 of parts a doorset, 395 minutes of the parts' own labour
    # and 85 of setting out, fixing and fire-stopping.
    test "says what its price is made of: components, labour in crew hours, and the margin" do
      evaluation = evaluate(@fd60_double)

      assert {evaluation.install_minutes_per_unit, evaluation.crew_hours,
              evaluation.component_cost, evaluation.labour_cost, evaluation.margin,
              evaluation.line_price} == {480, 96, 1_903_200, 499_200, 672_672, 3_075_072}
    end

    test "of another configuration takes only its parts' labour" do
      evaluation = evaluate(changed(@fd60_double, fire_rating: "FD30"))

      assert {evaluation.install_minutes_per_unit, evaluation.line_price} == {395, 2_725_380}
    end

    test "has the parts of each option it chose, counted per leaf where the catalogue says so" do
      quantities = Map.new(evaluate(@fd60_double).components, &{&1.sku, &1.quantity})

      assert quantities == %{
               "DS-CORE-FD60" => 2,
               "DS-FRAME-DBL" => 1,
               "DS-LEAF" => 2,
               "DS-HINGE-SET" => 2,
               "DS-FLUSH-BOLT" => 1,
               "DS-VP-FIRE" => 2,
               "DS-HW-PANIC" => 2,
               "DS-SEAL-INT" => 2,
               "DS-CLOSER-CERT" => 2
             }
    end
  end

  describe "requires" do
    test "a vision panel in a fire-rated doorset is fire-rated glass" do
      assert setting(evaluate(@fd60_double), "glazing") == {"vision_panel_fire_rated", :rule}
    end

    test "a value or a part a rule brings names the rule" do
      evaluation = evaluate(@fd60_double)
      rules = Map.new(evaluation.components, &{&1.sku, &1.rule})

      assert Enum.find(evaluation.configuration, &(&1.attribute == "glazing")).rule ==
               "fire_doors_take_fire_rated_glass"

      assert {rules["DS-SEAL-INT"], rules["DS-CLOSER-CERT"], rules["DS-LEAF"]} ==
               {"fire_rated_needs_seals_and_closer", "fire_rated_needs_seals_and_closer", nil}
    end

    test "keeps the product's and each component's label as the catalogue gives them now" do
      evaluation = evaluate(@fd60_double)
      labels = Map.new(evaluation.components, &{&1.sku, &1.label})

      assert {evaluation.product_label, labels["DS-FRAME-DBL"]} ==
               {KestrowSales.Catalog.family("doorset").label,
                KestrowSales.Catalog.component("DS-FRAME-DBL").label}
    end

    test "a vision panel in a doorset that is not fire-rated is standard glass" do
      evaluation = evaluate(changed(@fd60_double, fire_rating: "none"))

      assert setting(evaluation, "glazing") == {"vision_panel_standard", :rule}
      assert evaluation.required_qualifications == []
    end
  end

  test "excludes: a fire-rated doorset with standard glass is incompatible" do
    evaluation = evaluate(changed(@fd60_double, glazing: "vision_panel_standard"))

    assert evaluation.reasons == [
             %Reason{kind: :incompatible, rule: "no_standard_glass_in_fire_doors"}
           ]

    assert evaluation.line_price == nil
  end

  describe "range" do
    test "in the engineering band, a line is non-standard, and still priced for the engineer" do
      evaluation = evaluate(changed(@fd60_double, width_mm: "2300"))

      assert evaluation.reasons == [
               %Reason{kind: :non_standard, attribute: "width_mm", rule: "fd60_double_width"}
             ]

      assert evaluation.line_price != nil
    end

    test "above the engineering band, a line is incompatible" do
      evaluation = evaluate(changed(@fd60_double, width_mm: "2500"))

      assert evaluation.reasons == [
               %Reason{kind: :incompatible, attribute: "width_mm", rule: "fd60_double_width"}
             ]
    end
  end

  test "qualification: an electric lock needs an electrician" do
    evaluation = evaluate(changed(@fd60_double, hardware: "electric_lock"))

    assert evaluation.required_qualifications == ["fire_door_installer", "electrician"]
  end

  describe "a field" do
    test "nobody gave, with no default, is missing, with what to ask the customer" do
      evaluation = evaluate(Enum.reject(@fd60_double, &(elem(&1, 0) == "leaves")))

      assert evaluation.reasons == [
               %Reason{
                 kind: :missing,
                 attribute: "leaves",
                 question: "Are the doors single-leaf or double-leaf?"
               }
             ]

      assert {evaluation.components, evaluation.line_price} == {[], nil}
    end

    test "that stops a price leaves the price's parts empty" do
      evaluation = evaluate(Enum.reject(@fd60_double, &(elem(&1, 0) == "leaves")))

      assert {evaluation.component_cost, evaluation.labour_cost, evaluation.margin,
              evaluation.crew_hours} == {nil, nil, nil, nil}
    end

    test "nobody gave, with a default, takes the catalogue's default" do
      assert setting(evaluate(@fd60_double), "height_mm") == {"2040", :default}
    end

    test "read with too little confidence is uncertain" do
      fields = [
        build(:line_field, value: "10", confidence: 40, source: "about 10")
        | fields(tl(@fd60_double))
      ]

      assert [%Reason{kind: :uncertain, attribute: "quantity", question: question}] =
               Rules.evaluate("doorset", fields).reasons

      assert question =~ "about 10"
    end

    test "an estimator gave is certain, whatever was read before" do
      fields = [
        build(:line_field, value: "10", confidence: 100, given_by: :estimator)
        | fields(tl(@fd60_double))
      ]

      assert Rules.evaluate("doorset", fields).reasons == []
    end

    test "that is no option of its attribute is incompatible" do
      assert [%Reason{kind: :incompatible, attribute: "fire_rating"}] =
               evaluate(changed(@fd60_double, fire_rating: "FD120")).reasons
    end

    test "that is no whole number at or above its minimum is incompatible" do
      assert [%Reason{kind: :incompatible, attribute: "width_mm"}] =
               evaluate(changed(@fd60_double, width_mm: "wide")).reasons
    end
  end

  test "a quantity above the catalogue's most for one line is incompatible" do
    for quantity <- ["1001", "999999999999999"] do
      evaluation = evaluate(changed(@fd60_double, quantity: quantity))

      assert {evaluation.reasons, evaluation.line_price} ==
               {[%Reason{kind: :incompatible, attribute: "quantity"}], nil}
    end
  end

  test "a family the catalogue does not have is incompatible" do
    assert Rules.evaluate("window", fields(@fd60_double)).reasons == [
             %Reason{kind: :incompatible, rule: "family_not_in_catalogue"}
           ]
  end

  defp evaluate(values), do: Rules.evaluate("doorset", fields(values))

  defp fields(values) do
    for {attribute, value} <- values,
        do: build(:line_field, attribute: attribute, value: value, source: value)
  end

  defp changed(values, changes) do
    Enum.map(values, fn {attribute, value} ->
      {attribute, Keyword.get(changes, String.to_existing_atom(attribute), value)}
    end)
  end

  defp setting(evaluation, attribute) do
    setting = Enum.find(evaluation.configuration, &(&1.attribute == attribute))
    {setting.value, setting.origin}
  end
end
