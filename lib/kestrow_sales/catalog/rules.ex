defmodule KestrowSales.Catalog.Rules do
  @moduledoc """
  The rules engine: what the catalogue makes of one line's fields. It knows no product, only the
  catalogue's five kinds of rule, applied in this order:

  1. Each field is read against its attribute: **missing** when nobody gave it and the catalogue
     has no default, **incompatible** when it is no option of the attribute, or no whole number
     at or above its minimum, or a quantity above the catalogue's most for one line, **uncertain** when the reader read it with less confidence than the
     catalogue's `min_confidence`.
  2. `requires` rules with `sets` complete the configuration, such as a vision panel's glass in a
     fire-rated doorset.
  3. `excludes` rules make the line **incompatible**; `range` rules make it **non-standard** in
     their engineering band and **incompatible** above it.
  4. With every attribute known, the options' parts and the `requires` rules' `adds` give the
     components of one unit, which give its labour minutes and its longest lead time; `labour`
     rules add minutes no part brings; `qualification` rules give what its installers must hold.
     A part a rule added, and a value a rule set, name that rule.
  5. A line with a quantity, whose only reasons are non-standard, is priced by the catalogue
     contract's pricing, and its price is split into its components, its labour and the margin.

  It decides nothing: whether a line is priced, or goes to a person, is the quote's.
  """

  alias KestrowSales.Catalog
  alias KestrowSales.Contracts.Catalogue.DomainServices.Pricing
  alias KestrowSales.Domain.Values.{ComponentNeed, Evaluation, LineField, Reason, Setting}

  @doc "Evaluates the fields of a line of the product family `family` against the catalogue."
  @spec evaluate(String.t(), [LineField.t()]) :: Evaluation.t()
  def evaluate(family, fields), do: evaluate(Catalog.current(), family, fields)

  @doc "Evaluates as `evaluate/2` does, against `catalog`."
  @spec evaluate(Catalog.t(), String.t(), [LineField.t()]) :: Evaluation.t()
  def evaluate(catalog, family_id, fields) do
    case Map.fetch(catalog.families, family_id) do
      {:ok, family} -> evaluated(catalog, family, Map.new(fields, &{&1.attribute, &1}))
      :error -> unknown_family(catalog, family_id)
    end
  end

  defp evaluated(catalog, family, fields) do
    {quantity, quantity_reasons} = quantity(catalog, Map.get(fields, "quantity"))

    {settings, field_reasons} =
      family.attributes
      |> Enum.map(&attribute(catalog, &1, Map.get(fields, &1.id)))
      |> Enum.unzip()

    settings = family.rules |> Enum.reduce(Enum.reject(settings, &is_nil/1), &completed/2)
    configuration = Map.new(settings, &{&1.attribute, &1.value})
    complete? = Enum.count(settings) == Enum.count(family.attributes)

    reasons =
      quantity_reasons ++
        Enum.reject(field_reasons, &is_nil/1) ++
        Enum.flat_map(family.rules, &rule_reasons(&1, configuration))

    needs = needs(catalog, family, configuration, complete?)

    minutes =
      Enum.sum(Enum.map(needs, &(&1.quantity * catalog.components[&1.sku].install_minutes))) +
        labour(family.rules, configuration)

    cost = Enum.sum(Enum.map(needs, &(&1.quantity * &1.unit_price)))
    priced? = complete? and quantity != nil and Enum.all?(reasons, &(&1.kind == :non_standard))

    evaluation = %Evaluation{
      catalogue_version: catalog.version,
      family: family.id,
      product_label: family.label,
      quantity: quantity,
      configuration: settings,
      reasons: reasons,
      components: needs,
      required_qualifications: qualifications(family.rules, configuration),
      install_minutes_per_unit: if(complete?, do: minutes),
      parts_lead_days: needs |> Enum.map(& &1.lead_days) |> Enum.max(fn -> nil end)
    }

    if priced?, do: priced(evaluation, cost, minutes, quantity), else: evaluation
  end

  # The price, and what it is made of: the components and the labour of the whole line, and the
  # margin as the rest, so the three add up to the price whatever the rounding.
  defp priced(evaluation, cost, minutes, quantity) do
    line_price = Pricing.line_price(cost, minutes, quantity)
    component_cost = cost * quantity
    labour_cost = Pricing.labour_cost(minutes, quantity)

    %{
      evaluation
      | unit_price: Pricing.line_price(cost, minutes, 1),
        line_price: line_price,
        component_cost: component_cost,
        labour_cost: labour_cost,
        margin: line_price - component_cost - labour_cost,
        crew_hours: Pricing.crew_hours(minutes * quantity)
    }
  end

  defp unknown_family(catalog, family_id) do
    %Evaluation{
      catalogue_version: catalog.version,
      family: family_id,
      configuration: [],
      reasons: [%Reason{kind: :incompatible, rule: "family_not_in_catalogue"}],
      components: [],
      required_qualifications: []
    }
  end

  defp quantity(catalog, field) do
    question = catalog.quantity.question

    case read(field) do
      :missing ->
        {nil, [%Reason{kind: :missing, attribute: "quantity", question: question}]}

      {:ok, value, field} ->
        quantity_of(catalog, Integer.parse(value), field)
    end
  end

  defp quantity_of(catalog, {quantity, ""}, field)
       when quantity > 0 and quantity <= catalog.quantity.max,
       do: {quantity, uncertain(catalog, field, catalog.quantity.label, value_label(field.value))}

  defp quantity_of(_catalog, _parsed, _field),
    do: {nil, [%Reason{kind: :incompatible, attribute: "quantity"}]}

  # A value the reader read with less confidence than the catalogue trusts. A person's is certain.
  defp uncertain(catalog, %LineField{given_by: :read} = field, label, shown) do
    if field.confidence < catalog.min_confidence do
      [
        %Reason{
          kind: :uncertain,
          attribute: field.attribute,
          question:
            "Can you confirm the #{String.downcase(label)}? We read #{shown}#{from(field)}."
        }
      ]
    else
      []
    end
  end

  defp uncertain(_catalog, _field, _label, _shown), do: []

  defp from(%LineField{source: nil}), do: ""
  defp from(%LineField{source: source}), do: " from \"#{source}\""

  # One attribute's setting, or nil, and its reason, or nil.
  defp attribute(catalog, attribute, field) do
    case read(field) do
      :missing -> defaulted(attribute)
      {:ok, value, field} -> given(catalog, attribute, value, field)
    end
  end

  defp read(%LineField{value: value} = field) when is_binary(value) and value != "",
    do: {:ok, value, field}

  defp read(_field), do: :missing

  defp defaulted(%{default: nil} = attribute),
    do: {nil, %Reason{kind: :missing, attribute: attribute.id, question: attribute.question}}

  defp defaulted(attribute),
    do: {%Setting{attribute: attribute.id, value: attribute.default, origin: :default}, nil}

  defp given(catalog, attribute, value, field) do
    if valid?(attribute, value) do
      shown = attribute |> option_label(value) |> value_label()
      reason = catalog |> uncertain(field, attribute.label, shown) |> List.first()
      {%Setting{attribute: attribute.id, value: value, origin: field.given_by}, reason}
    else
      {nil, %Reason{kind: :incompatible, attribute: attribute.id, question: attribute.question}}
    end
  end

  defp valid?(%{options: nil, min: min}, value) do
    case Integer.parse(value) do
      {number, ""} -> number >= (min || 0)
      _other -> false
    end
  end

  defp valid?(%{options: options}, value), do: Enum.any?(options, &(&1.id == value))

  defp option_label(%{options: nil}, value), do: value

  defp option_label(%{options: options}, value),
    do: Enum.find_value(options, value, &(&1.id == value && &1.label))

  defp value_label(value), do: "\"#{value}\""

  # A `requires` rule that sets an attribute, where its condition holds.
  defp completed(%{type: :requires, sets: sets} = rule, settings) when map_size(sets) > 0 do
    configuration = Map.new(settings, &{&1.attribute, &1.value})

    if holds?(rule, configuration) do
      Enum.map(settings, &set(&1, rule))
    else
      settings
    end
  end

  defp completed(_rule, settings), do: settings

  defp set(%Setting{attribute: attribute} = setting, rule) do
    case Map.fetch(rule.sets, attribute) do
      {:ok, value} -> %{setting | value: value, origin: :rule, rule: rule.id}
      :error -> setting
    end
  end

  defp holds?(rule, configuration),
    do: Enum.all?(rule.when, fn {attribute, values} -> configuration[attribute] in values end)

  defp rule_reasons(%{type: :excludes} = rule, configuration) do
    if holds?(rule, configuration),
      do: [%Reason{kind: :incompatible, rule: rule.id}],
      else: []
  end

  defp rule_reasons(%{type: :range} = rule, configuration) do
    with true <- holds?(rule, configuration),
         {number, ""} <- Integer.parse(configuration[rule.attribute] || "") do
      band(rule, number)
    else
      _does_not_apply -> []
    end
  end

  defp rule_reasons(_rule, _configuration), do: []

  defp band(rule, number) when number > rule.engineering_max,
    do: [%Reason{kind: :incompatible, attribute: rule.attribute, rule: rule.id}]

  defp band(rule, number) when number > rule.standard_max,
    do: [%Reason{kind: :non_standard, attribute: rule.attribute, rule: rule.id}]

  defp band(_rule, _number), do: []

  defp needs(_catalog, _family, _configuration, false), do: []

  defp needs(catalog, family, configuration, true) do
    chosen =
      Enum.flat_map(family.attributes, fn attribute ->
        option = Enum.find(attribute.options || [], &(&1.id == configuration[attribute.id]))
        for part <- (option && option.parts) || [], do: {part, nil}
      end)

    added =
      for %{type: :requires} = rule <- family.rules,
          holds?(rule, configuration),
          part <- rule.adds,
          do: {part, rule.id}

    (chosen ++ added)
    |> Enum.map(fn {part, rule} ->
      {part.sku, part.quantity * times(family, configuration, part.times), rule}
    end)
    |> Enum.reduce([], &merged/2)
    |> Enum.reverse()
    |> Enum.map(fn {sku, quantity, rule} -> need(catalog.components[sku], quantity, rule) end)
  end

  # Minutes of one unit that no part brings: setting out, fixing, fire-stopping.
  defp labour(rules, configuration) do
    rules
    |> Enum.filter(&(&1.type == :labour and holds?(&1, configuration)))
    |> Enum.map(& &1.minutes)
    |> Enum.sum()
  end

  defp times(_family, _configuration, nil), do: 1

  defp times(family, configuration, attribute) do
    family.attributes
    |> Enum.find(&(&1.id == attribute))
    |> Map.fetch!(:options)
    |> Enum.find(&(&1.id == configuration[attribute]))
    |> Map.fetch!(:count)
  end

  # A component both an option and a rule bring names the rule: without it, it would be fewer.
  defp merged({sku, quantity, rule}, needs) do
    case List.keyfind(needs, sku, 0) do
      {^sku, earlier, by} -> List.keyreplace(needs, sku, 0, {sku, earlier + quantity, by || rule})
      nil -> [{sku, quantity, rule} | needs]
    end
  end

  defp need(component, quantity, rule),
    do: %ComponentNeed{
      sku: component.sku,
      quantity: quantity,
      unit_price: component.unit_price,
      lead_days: component.lead_days,
      rule: rule,
      label: component.label
    }

  defp qualifications(rules, configuration) do
    for %{type: :qualification} = rule <- rules,
        holds?(rule, configuration),
        uniq: true,
        do: rule.qualification
  end
end
