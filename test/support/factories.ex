defmodule KestrowSales.Factories do
  @moduledoc """
  The tests' data, with ExMachina: `build(:name)` or `insert(:name)`, with any field given in its
  place. A struct more than one test builds gets a factory here, rather than a helper in a test
  file (TESTING.md, "Doubles"). The test cases import it.

  The three inquiries are the demonstration's, as a page's form sends them: one priced without a
  person, one for an estimator, one for an engineer.
  """

  use ExMachina.Ecto, repo: KestrowSales.Repo

  alias KestrowSales.Contracts.Quoting.ReadModels.Quotes.Row
  alias KestrowSales.Domain.Values.{ComponentNeed, Evaluation, LineField, QuoteLine}

  def leeds_inquiry_factory do
    %{
      "channel" => "email",
      "customer_name" => "Harrowgate Construction Ltd",
      "raw_text" =>
        "Hello, we need 12 FD60 double-leaf doorsets, 1800 wide, with vision panels and " <>
          "panic bars, site in Leeds, needed by the end of January. Thanks, Dan"
    }
  end

  def vague_inquiry_factory do
    %{
      "channel" => "whatsapp",
      "customer_name" => "Calder Valley Schools Trust",
      "raw_text" => "Hi, can you price about 10 fire doors, standard size, some with glass? Ta"
    }
  end

  def plant_room_inquiry_factory do
    %{
      "channel" => "email",
      "customer_name" => "Don Valley Engineering Ltd",
      "raw_text" =>
        "Could you quote for an FD60 single leaf doorset, 1150 wide, for the plant room at " <>
          "our Sheffield site? Regards, Priya"
    }
  end

  def site_details_factory do
    %{
      "site_address" => "Kirkstall Works, Unit 4, Leeds",
      "postcode" => "LS4 2QB",
      "requested_from" => "2027-01-11",
      "requested_to" => "2027-01-29"
    }
  end

  def line_field_factory do
    %LineField{
      attribute: "quantity",
      value: "12",
      confidence: 95,
      source: "12",
      given_by: :read
    }
  end

  def estimate_request_factory do
    %{
      required_qualifications: ["fire_door_installer"],
      install_hours: 96,
      parts_lead_days: 21,
      requested_from: ~D[2027-01-11],
      postcode: "LS4 2QB"
    }
  end

  def installation_estimate_factory do
    %{
      earliest_start: ~D[2027-01-18],
      estimated_end: ~D[2027-01-26],
      limited_by: :parts,
      qualified_installers: 3
    }
  end

  def accepted_quote_factory do
    %Row{
      quote_id: "3f6c1a2e-0a4b-4c8e-9a51-1d2e3f4a5b01",
      reference: "KQ-0147",
      status: :accepted,
      channel: :email,
      customer_name: "Harrowgate Construction Ltd",
      raw_text: "We need 12 FD60 double-leaf doorsets.",
      received_at: ~U[2026-11-24 08:40:00.000000Z],
      site_address: "Kirkstall Works, Unit 4, Leeds",
      postcode: "LS4 2QB",
      requested_from: ~D[2027-01-11],
      requested_to: ~D[2027-01-29],
      order_id: "9a7d2c40-5e1b-4f3a-8c6d-2b1e0f9a8c04",
      handover: :pending,
      questions_asked: [],
      lines: [build(:quote_line)]
    }
  end

  def quote_line_factory do
    %QuoteLine{
      line_id: "line-1",
      fields: [],
      progress: :priced,
      evaluation: %Evaluation{
        catalogue_version: "2026-11-demo-2",
        family: "doorset",
        quantity: 12,
        configuration: [],
        reasons: [],
        components: [build(:component_need)],
        required_qualifications: ["fire_door_installer"],
        install_minutes_per_unit: 480
      }
    }
  end

  def component_need_factory do
    %ComponentNeed{sku: "DS-SEAL-INT", quantity: 2, unit_price: 2_900, lead_days: 7}
  end

  def order_factory do
    %{
      order_id: "9a7d2c40-5e1b-4f3a-8c6d-2b1e0f9a8c04",
      quote_reference: "KQ-0147",
      customer_name: "Harrowgate Construction Ltd",
      site_address: "Kirkstall Works, Unit 4, Leeds",
      postcode: "LS4 2QB",
      requested_from: ~D[2027-01-11],
      requested_to: ~D[2027-01-29],
      lines: [
        %{
          line_id: "line-1",
          product_label: "Doorset",
          configuration: [
            %{attribute: "fire_rating", value: "FD60"},
            %{attribute: "leaves", value: "double"}
          ],
          quantity: 12,
          components: [
            %{
              sku: "DS-SEAL-INT",
              label: "Intumescent seal and smoke brush set, per leaf",
              quantity: 2,
              lead_days: 7
            }
          ],
          required_qualifications: ["fire_door_installer"],
          install_minutes_per_unit: 480
        }
      ]
    }
  end

  def order_status_factory do
    %{
      order_reference: "KO-0093",
      stage: "kitting",
      status: "window_confirmed",
      confirmed_from: ~D[2027-01-18],
      confirmed_to: ~D[2027-01-26],
      confirmed_by: nil,
      proposed_from: nil,
      proposed_to: nil,
      kit_status: "to_pick",
      kit_ready_by: ~D[2027-01-14],
      crew_assigned: false,
      crew: [],
      reached: %{"received_at" => "2026-11-24T10:00:00Z"}
    }
  end
end
