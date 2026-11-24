defmodule KestrowSales.Catalog.Loader do
  @moduledoc """
  Reads the catalogue's JSON into plain data, and refuses one that contradicts itself: two
  components of one SKU, two families or two options of one attribute under one id, a part
  naming no component or counted less than once, a rule naming no attribute or no option, a
  default that is no option, a labour rule without its minutes. It raises, naming what is wrong, so a broken catalogue fails
  the build rather than a quote.
  """

  @rule_types %{
    "requires" => :requires,
    "excludes" => :excludes,
    "range" => :range,
    "qualification" => :qualification,
    "labour" => :labour
  }

  @doc "The catalogue the JSON at `path` describes."
  @spec load!(Path.t()) :: map()
  def load!(path), do: path |> File.read!() |> Jason.decode!() |> catalog()

  defp catalog(json) do
    components = Map.new(json["components"], &component/1)
    unique!(Enum.map(json["components"], & &1["sku"]), "component")
    unique!(Enum.map(json["families"], & &1["id"]), "family")

    %{
      version: string!(json, "version"),
      currency: string!(json, "currency"),
      labour_pence_per_hour: integer!(json, "labour_pence_per_hour"),
      margin_percent: integer!(json, "margin_percent"),
      min_confidence: integer!(json, "min_confidence"),
      quantity: %{
        label: string!(json["quantity"], "label"),
        question: string!(json["quantity"], "question"),
        max: integer!(json["quantity"], "max")
      },
      components: components,
      families: Map.new(json["families"], &family(&1, components))
    }
  end

  defp component(json) do
    sku = string!(json, "sku")

    {sku,
     %{
       sku: sku,
       label: string!(json, "label"),
       unit_price: integer!(json, "unit_price_pence"),
       lead_days: integer!(json, "lead_days"),
       install_minutes: integer!(json, "install_minutes")
     }}
  end

  defp family(json, components) do
    id = string!(json, "id")
    attributes = Enum.map(json["attributes"], &attribute(&1, components))
    by_id = Map.new(attributes, &{&1.id, &1})
    rules = Enum.map(json["rules"], &rule(&1, by_id, components))

    unique!(Enum.map(attributes, & &1.id), "attribute of #{id}")
    unique!(Enum.map(rules, & &1.id), "rule of #{id}")
    parts = Enum.flat_map(attributes, &Enum.flat_map(&1.options || [], fn o -> o.parts end))
    Enum.each(parts ++ Enum.flat_map(rules, & &1.adds), &counted!(&1, by_id))

    {id, %{id: id, label: string!(json, "label"), attributes: attributes, rules: rules}}
  end

  defp attribute(json, components) do
    id = string!(json, "id")

    attribute = %{
      id: id,
      label: string!(json, "label"),
      question: string!(json, "question"),
      default: json["default"],
      options: options(json["options"], components),
      min: get_in(json, ["number", "min"])
    }

    default!(attribute)
  end

  defp options(nil, _components), do: nil

  defp options(json, components) do
    options =
      for option <- json do
        %{
          id: string!(option, "id"),
          label: string!(option, "label"),
          count: option["count"] && positive!(option, "count"),
          parts: Enum.map(option["parts"] || [], &part(&1, components))
        }
      end

    unique!(Enum.map(options, & &1.id), "option")
    options
  end

  defp part(json, components) do
    sku = string!(json, "sku")
    known!(Map.has_key?(components, sku), "component #{sku}")
    %{sku: sku, quantity: positive!(json, "quantity"), times: json["times"]}
  end

  defp rule(json, attributes, components) do
    type = Map.fetch!(@rule_types, string!(json, "type"))
    id = string!(json, "id")

    rule = %{
      id: id,
      type: type,
      label: string!(json, "label"),
      when: Map.new(json["when"] || %{}, &condition(&1, attributes, id)),
      adds: Enum.map(json["adds"] || [], &part(&1, components)),
      sets: Map.new(json["sets"] || %{}, &setting(&1, attributes, id)),
      attribute: json["attribute"],
      standard_max: json["standard_max"],
      engineering_max: json["engineering_max"],
      qualification: json["qualification"],
      minutes: json["minutes"]
    }

    rule!(rule, attributes)
  end

  defp condition({attribute, values}, attributes, rule) do
    Enum.each(values, &option!(attributes, attribute, &1, rule))
    {attribute, values}
  end

  defp setting({attribute, value}, attributes, rule) do
    option!(attributes, attribute, value, rule)
    {attribute, value}
  end

  defp rule!(%{type: :range} = rule, attributes) do
    attribute = Map.get(attributes, rule.attribute)

    known!(
      attribute != nil and attribute.options == nil,
      "number #{rule.attribute} in #{rule.id}"
    )

    known!(
      is_integer(rule.standard_max) and is_integer(rule.engineering_max) and
        rule.standard_max <= rule.engineering_max,
      "standard and engineering bands in #{rule.id}"
    )

    rule
  end

  defp rule!(%{type: :qualification} = rule, _attributes) do
    known!(is_binary(rule.qualification), "qualification of #{rule.id}")
    rule
  end

  defp rule!(%{type: :labour} = rule, _attributes) do
    known!(is_integer(rule.minutes) and rule.minutes > 0, "minutes of #{rule.id}")
    rule
  end

  defp rule!(rule, _attributes), do: rule

  defp option!(attributes, attribute, value, rule) do
    options = attributes |> Map.get(attribute, %{options: []}) |> Map.get(:options) || []
    known!(Enum.any?(options, &(&1.id == value)), "option #{value} of #{attribute} in #{rule}")
  end

  defp default!(%{default: nil} = attribute), do: attribute

  defp default!(%{options: nil, default: default} = attribute) do
    known!(match?({_n, ""}, Integer.parse(default)), "default of #{attribute.id}")
    attribute
  end

  defp default!(%{options: options, default: default} = attribute) do
    known!(Enum.any?(options, &(&1.id == default)), "default of #{attribute.id}")
    attribute
  end

  # A part counted per option of another attribute (`times`) needs that attribute to give
  # every option a count.
  defp counted!(%{times: nil}, _attributes), do: :ok

  defp counted!(%{times: times}, attributes) do
    counted = Map.get(attributes, times, %{options: nil})
    known!(Enum.all?(counted.options || [nil], &is_integer(&1[:count])), "count of #{times}")
  end

  defp unique!(ids, what),
    do: known!(Enum.uniq(ids) == ids, "a single #{what} by each id")

  defp string!(json, key) do
    value = json[key]
    known!(is_binary(value), key)
    value
  end

  # A count of something there is at least one of: a part's quantity, an option's count.
  defp positive!(json, key) do
    value = json[key]
    known!(is_integer(value) and value >= 1, "#{key} of at least 1")
    value
  end

  defp integer!(json, key) do
    value = json[key]
    known!(is_integer(value) and value >= 0, key)
    value
  end

  defp known!(true, _what), do: :ok

  defp known!(false, what),
    do: raise(ArgumentError, "the catalogue has no valid #{what}")
end
