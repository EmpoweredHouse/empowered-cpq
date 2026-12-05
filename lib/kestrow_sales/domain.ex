defmodule KestrowSales.Domain do
  @moduledoc """
  The words Kestrow & Sons' sales contracts share: selling engineered building products from a
  customer's inquiry to an order field service installs, and the product range it is sold from.

  Its `name` is the application's name in EHOS, so its capabilities are `kestrow-sales.<command>`
  and its roles `kestrow-sales.<actor>`. The vocabulary is in
  `deps/ehos_contract/packages/ehos_contract/docs/contract.md`.
  """

  use EhosContract.Domain, name: :"kestrow-sales", language: :en

  subdomain :selling, "Selling and installing engineered products", type: :core
  subdomain :product_range, "The product range", type: :supporting

  context :quoting, "Quoting", subdomain: :selling do
    term "Inquiry",
      definition: "What a customer asks for, in their own words, by email or WhatsApp"

    term "Quote",
      definition:
        "Kestrow's priced offer for one inquiry, from the inquiry received to the order handed over"

    term "Reference",
      definition: "The quote's short name, which the customer and field service see"

    term "Channel", definition: "How the inquiry arrived: email or WhatsApp"
    term "Customer", definition: "The company that sent the inquiry and receives the quote"

    term "Line",
      definition: "One product of a quote, in one configuration, with how many of it are wanted"

    term "Field",
      definition:
        "One thing a line needs to be priced, an attribute of its product or its quantity, as read or given"

    term "Confidence",
      definition: "How sure the inquiry reader is of a value it read, in percent"

    term "Source",
      definition:
        "The words of the inquiry a value was read from, quoted as the customer wrote them"

    term "Reason",
      definition:
        "Why a line cannot be priced without a person: something missing, uncertain, incompatible or non-standard"

    term "Question",
      definition: "What an estimator could ask the customer to settle a reason"

    term "Evaluation",
      definition:
        "What the catalogue's rules make of a line: its configuration, its reasons, its components, its labour and its price"

    term "Progress", definition: "Where a line stands: checked, with a person, or priced"
    term "Site", definition: "Where the products are installed: its address and postcode"
    term "Hint", definition: "What an inquiry says of something, before a person confirms it"

    term "Installation estimate",
      definition:
        "Field service's estimate of the earliest start and the end of an installation, unconfirmed until a planner confirms a window"

    term "Installer",
      definition: "A person of field service's crews who installs; some hold qualifications"

    term "Limited by",
      definition: "What sets the earliest start of an installation: the parts, or the crews"

    term "Order",
      definition:
        "What field service installs once a customer accepts a quote, under the id sales gave it"

    term "Handover",
      definition:
        "Passing an accepted quote to field service as an order, published the moment the customer accepts"

    term "Pipeline", definition: "The quotes, by where each stands"

    term "Route",
      definition: "Who a quote needed before it was priced: nobody, an estimator or an engineer"

    term "Contact", definition: "The person at the customer who wrote the inquiry"
    term "Status", definition: "Where a quote stands in the pipeline"

    term "Price",
      definition:
        "What a line costs the customer, as the catalogue prices it; there are no discounts"

    term "Total", definition: "The price of a quote: the sum of its lines' prices"
    term "Received", definition: "When the inquiry arrived"
    term "Requested", definition: "The dates the customer asked for the installation between"
  end

  context :catalog, "Catalogue", subdomain: :product_range do
    term "Product family",
      definition: "A kind of product Kestrow makes and installs, such as the doorset"

    term "Attribute",
      definition: "What a customer chooses of a product, such as its fire rating or its width"

    term "Configuration", definition: "The value of every attribute of one line"

    term "Component",
      definition: "A part a product is made of, with its list price and its lead time"

    term "Rule",
      definition:
        "What the catalogue requires, excludes or limits, and the qualifications it asks"

    term "Labour", definition: "The minutes it takes to install one unit of a product"

    term "Margin",
      definition: "Kestrow's part of a price, on top of its components and its labour"

    term "Qualification",
      definition: "What an installer must hold to install a configuration, such as fire doors"

    term "Price",
      definition:
        "Components at list price, plus labour, plus Kestrow's margin; there are no discounts"

    term "Lead time", definition: "The working days from ordering a component to having it"
    term "Crew hours", definition: "Installation time, booked in whole hours"
  end

  actor :estimator, :human, "Estimator" do
    responsibility :quotes, "Turns every inquiry into a quote the customer can say yes to"
  end

  actor :engineer, :human, "Engineer" do
    responsibility :non_standard, "Decides whether a non-standard line can be made"
  end

  # The application's own code reading an inquiry: it records what the inquiry reader read.
  actor :reading_assistant, :system, "Reading assistant"

  # The seed's, which records sample data in an ephemeral environment (`KestrowSales.Seed`): a
  # command it issues names it in `by:`, beside the person who issues it.
  actor :sample_data, :system, "Sample data"

  external :inquiry_reader, "Reading inquiries",
    direction: :outbound,
    unavailable_looks_like: "Inquiries wait unread, and an estimator fills the form by hand" do
    operation :read_inquiry, "Read an inquiry into the fields of its lines"
  end

  external :field_service, "Field service",
    direction: :bidirectional,
    unavailable_looks_like:
      "Quotes cannot be estimated for installation, and an accepted quote's order waits on the bus until field service takes it"

  value :money, :integer, unit: :pence, label: "Amount in pounds sterling" do
    invariant :not_negative, "An amount is never negative",
      violated_by: [-1],
      satisfied_by: [0, 41_250]
  end

  value :confidence, :integer, label: "Confidence, in percent" do
    invariant :a_percentage, "A confidence is between 0 and 100",
      violated_by: [-1, 101],
      satisfied_by: [0, 70, 100]
  end

  value :code, :string, code: true, label: "A code of the catalogue" do
    invariant :one_word, "A code is one word of letters, digits, hyphens and underscores",
      violated_by: ["", "two words", "-leading"],
      satisfied_by: ["fire_rating", "FD60", "1800", "DS-FRAME-SGL"]
  end

  value :channel, {:enum, [email: "Email", whatsapp: "WhatsApp"]}, label: "Channel"

  value :origin,
        {:enum,
         [
           read: "Read from the inquiry",
           estimator: "Given by an estimator",
           default: "Catalogue default",
           rule: "Set by a catalogue rule"
         ]},
        label: "Where a value came from"

  value :reason_kind,
        {:enum,
         [
           missing: "Missing",
           uncertain: "Uncertain",
           incompatible: "Incompatible",
           non_standard: "Non-standard"
         ]},
        label: "Kind of reason"

  value :line_progress,
        {:enum,
         [
           checked: "Checked against the catalogue",
           with_estimator: "With an estimator",
           with_engineer: "With an engineer",
           approved: "Approved by an engineer",
           priced: "Priced"
         ]},
        label: "Progress of a line"

  value :quote_status,
        {:enum,
         [
           received: "Received",
           read: "Read",
           in_review: "In review",
           priced: "Priced",
           sent: "Sent",
           accepted: "Accepted",
           declined: "Declined",
           expired: "Expired",
           handed_over: "Handed over"
         ]},
        label: "Status of a quote"

  value :limited_by, {:enum, [parts: "Parts", crew: "Crew"]}, label: "Limited by"

  value :handover,
        {:enum, [not_due: "Not due", pending: "Pending", handed_over: "Handed over"]},
        label: "Handover"

  value :reader,
        {:enum, [reading_assistant: "The reading assistant", estimator: "An estimator, by hand"]},
        label: "Who read an inquiry"

  value :decision,
        {:enum, [approved: "Approved", rejected: "Rejected"]},
        label: "An engineer's decision on a non-standard line"

  value :route,
        {:enum,
         [
           auto: "Priced without a person",
           estimator: "Through an estimator",
           engineer: "Through an engineer"
         ]},
        label: "Who a quote needed before it was priced"

  value :line_field, label: "A field of a line, as read or given" do
    field :attribute, :code, label: "Attribute, or quantity"
    field :value, :code, optional: true, label: "Value, empty when unknown"
    field :confidence, :confidence
    field :source, :string, optional: true, label: "The words it was read from"
    field :given_by, :origin
  end

  value :line_read, label: "A line as the reader read it" do
    field :line_id, :id
    field :family, :code, label: "Product family"
    field :fields, {:list, :line_field}
  end

  value :correction, label: "A value an estimator gives a field of a line" do
    field :attribute, :code, label: "Attribute, or quantity"
    field :value, :code, optional: true, label: "Value, empty to clear it"
  end

  value :setting, label: "One attribute of a configuration" do
    field :attribute, :code
    field :value, :code
    field :origin, :origin
    field :rule, :code, optional: true, label: "The catalogue rule that set it"
  end

  value :reason, label: "Why a line cannot be priced without a person" do
    field :kind, :reason_kind
    field :attribute, :code, optional: true
    field :rule, :code, optional: true, label: "The catalogue rule that gave it"
    field :question, :string, optional: true, label: "What to ask the customer"
  end

  value :component_need, label: "Components one unit of a line needs" do
    field :sku, :code
    field :quantity, :integer, label: "Per unit of the line"
    field :unit_price, :money
    field :lead_days, :integer
    field :rule, :code, optional: true, label: "The catalogue rule that added it"
    field :label, :string, optional: true, label: "What the catalogue called it then"
  end

  value :estimate_asked, label: "What field service was asked to estimate" do
    field :required_qualifications, {:list, :code}
    field :install_hours, :integer
    field :parts_lead_days, :integer
    field :requested_from, :date
    field :postcode, :string
  end

  value :configuration_choice, label: "One attribute of an order line's configuration" do
    field :attribute, :code
    field :value, :code
  end

  value :order_component, label: "A component of one unit of an order line" do
    field :sku, :code
    field :label, :string, label: "What the catalogue called it"
    field :quantity, :integer, label: "Per unit of the line"
    field :lead_days, :integer
  end

  value :order_line, label: "A line of an order, as field service installs it" do
    field :line_id, :id
    field :product_label, :string
    field :configuration, {:list, :configuration_choice}
    field :quantity, :integer
    field :components, {:list, :order_component}
    field :required_qualifications, {:list, :code}
    field :install_minutes_per_unit, :integer
  end

  value :evaluation, label: "What the catalogue's rules make of a line" do
    field :catalogue_version, :code
    field :family, :code

    field :product_label, :string,
      optional: true,
      label: "What the catalogue called the product then"

    field :quantity, :integer, optional: true
    field :configuration, {:list, :setting}
    field :reasons, {:list, :reason}
    field :components, {:list, :component_need}
    field :required_qualifications, {:list, :code}
    field :install_minutes_per_unit, :integer, optional: true
    field :parts_lead_days, :integer, optional: true
    field :unit_price, :money, optional: true
    field :line_price, :money, optional: true
    field :component_cost, :money, optional: true, label: "The line's components, at list price"
    field :labour_cost, :money, optional: true, label: "The line's labour, at the labour rate"
    field :margin, :money, optional: true, label: "The rest of the line's price"
    field :crew_hours, :integer, optional: true, label: "The line's labour, in whole hours"
  end

  value :quote_line, label: "A line of a quote, as it stands" do
    field :line_id, :id
    field :fields, {:list, :line_field}
    field :evaluation, :evaluation
    field :progress, :line_progress

    field :referred_with, {:list, :reason},
      optional: true,
      label: "The reasons the line was referred to a person with, each once"

    field :decision, :decision, optional: true, label: "What an engineer decided of the line"
    field :decision_note, :string, optional: true
    field :decided_by, :string, optional: true, label: "The engineer, by their id"
    field :decided_at, :timestamp, optional: true
  end

  # What an AI assistant sees of every contract of this domain, unless the contract answers for
  # itself (`EhosContract.Assistant`): nothing is open by default, and the person confirms each
  # command and recording a contract opens. A domain never features a capability.
  @behaviour EhosContract.Assistant

  alias EhosContract.Assistant.Capability

  @impl EhosContract.Assistant
  def exposure(%Capability{}), do: :hidden

  @impl EhosContract.Assistant
  def confirm?(%Capability{kind: kind}) when kind in [:command, :record], do: true
  def confirm?(%Capability{}), do: false
end
