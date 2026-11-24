defmodule KestrowSales.FieldService.WireTest do
  use ExUnit.Case, async: true

  import KestrowSales.Factories

  alias KestrowSales.FieldService.Wire

  test "an estimate is asked with the qualifications comma-separated and the date in ISO 8601" do
    request =
      build(:estimate_request, required_qualifications: ["fire_door_installer", "electrician"])

    assert Wire.estimate_params(request) == [
             required_qualifications: "fire_door_installer,electrician",
             install_hours: request.install_hours,
             parts_lead_days: request.parts_lead_days,
             requested_from: "2027-01-11",
             postcode: request.postcode
           ]
  end

  test "the estimate is read from the query's one row" do
    body = %{
      "row" => %{
        "earliest_start" => "2027-01-18",
        "estimated_end" => "2027-01-26",
        "limited_by" => "parts",
        "qualified_installers" => 3
      }
    }

    assert Wire.estimate(body) == {:ok, build(:installation_estimate)}
  end

  test "with no qualified crew free within a year, there is no estimate" do
    body = %{
      "row" => %{
        "earliest_start" => nil,
        "estimated_end" => nil,
        "limited_by" => "crew",
        "qualified_installers" => 0
      }
    }

    assert Wire.estimate(body) == {:error, :no_crew_free}
  end

  test "an estimate whose date sales cannot read is unexpected, not a crash" do
    body = %{"row" => %{"earliest_start" => "18/01/2027", "estimated_end" => "2027-01-26"}}

    assert Wire.estimate(body) == {:error, {:unexpected, :answer}}
  end

  test "an order's progress whose date sales cannot read is unexpected, not a crash" do
    assert Wire.order_status(%{"row" => %{"stage" => "kitting", "kit_ready_by" => "soon"}}) ==
             {:error, {:unexpected, :answer}}
  end

  test "an answer whose row is no row is unexpected, not a crash" do
    assert Wire.estimate(%{"row" => []}) == {:error, {:unexpected, :answer}}
    assert Wire.order_status(%{"row" => "kitting"}) == {:error, {:unexpected, :answer}}
  end

  test "EHOS not giving a credential now is not field service's outage" do
    assert Enum.map(
             [:refused, :signed_out, :ehos_unavailable, :renewal_busy],
             &Wire.credential_refusal/1
           ) ==
             [:refused, :signed_out, :ehos_unavailable, :ehos_unavailable]
  end

  test "an order goes with its dates in ISO 8601, and its configuration as pairs" do
    order = build(:order)
    sent = Wire.order(order)

    assert {sent.requested_from, sent.requested_to} == {"2027-01-11", "2027-01-29"}

    assert hd(sent.lines).configuration == [
             %{attribute: "fire_rating", value: "FD60"},
             %{attribute: "leaves", value: "double"}
           ]

    assert Jason.decode!(Jason.encode!(sent))["lines"] |> hd() |> Map.fetch!("configuration") ==
             [
               %{"attribute" => "fire_rating", "value" => "FD60"},
               %{"attribute" => "leaves", "value" => "double"}
             ]
  end

  test "an order's progress keeps a timestamp for each stage it reached" do
    body = %{
      "row" => %{
        "order_reference" => "KO-0093",
        "stage" => "kitting",
        "status" => "window_confirmed",
        "confirmed_from" => "2027-01-18",
        "confirmed_to" => "2027-01-26",
        "proposed_from" => nil,
        "proposed_to" => nil,
        "kit_status" => "to_pick",
        "kit_ready_by" => "2027-01-14",
        "crew_assigned" => false,
        "crew" => [],
        "received_at" => "2026-11-24T10:00:00Z",
        "kitted_at" => nil
      }
    }

    assert Wire.order_status(body) == {:ok, build(:order_status)}
  end

  test "an order's crew is the installers booked for its confirmed window, by name" do
    body = %{
      "row" => %{
        "confirmed_from" => "2027-01-18",
        "confirmed_to" => "2027-01-25",
        "crew" => [
          %{
            "name" => "Dan Whitfield",
            "window_from" => "2027-01-18",
            "window_to" => "2027-01-25"
          },
          %{
            "name" => "Joe Barraclough",
            "window_from" => "2027-01-18",
            "window_to" => "2027-01-25"
          },
          %{"name" => "Priya Nair", "window_from" => "2027-01-11", "window_to" => "2027-01-15"},
          %{"name" => "Tom Ashworth", "window_from" => "2027-01-18", "window_to" => "2027-01-22"}
        ]
      }
    }

    assert {:ok, progress} = Wire.order_status(body)

    assert {progress.crew, progress.confirmed_from} ==
             {["Dan Whitfield", "Joe Barraclough"], ~D[2027-01-18]}

    {:ok, unconfirmed} =
      Wire.order_status(%{"row" => %{"crew" => [%{"name" => "Dan Whitfield"}]}})

    assert unconfirmed.crew == []
  end

  test "an order's window names who confirmed it, by id and by the name EHOS gave" do
    confirmers =
      for {id, name} <- [{"u-rachel", "Rachel Hirst"}, {"u-rachel", nil}, {nil, nil}, {"", "X"}] do
        row = %{"window_confirmed_by" => id, "window_confirmed_by_name" => name}
        {:ok, progress} = Wire.order_status(%{"row" => row})
        progress.confirmed_by
      end

    assert confirmers == [
             %{id: "u-rachel", name: "Rachel Hirst"},
             %{id: "u-rachel", name: nil},
             nil,
             nil
           ]
  end

  test "an order's number that is not one word is left out" do
    numbers =
      for reference <- ["KO 0093", "", 93] do
        {:ok, progress} = Wire.order_status(%{"row" => %{"order_reference" => reference}})
        progress.order_reference
      end

    assert numbers == [nil, nil, nil]
  end

  test "an order field service does not have is not found" do
    assert Wire.order_status(%{"row" => nil}) == {:error, :not_found}
  end

  describe "an answer" do
    test "taken is its body" do
      assert Wire.answer({200, %{"command_id" => "c-1"}}) == {:ok, %{"command_id" => "c-1"}}
    end

    test "refused on a rule names the rule" do
      assert Wire.answer({422, %{"rejected" => "accepted_once"}}) ==
               {:error, {:rejected, "accepted_once"}}
    end

    test "refused for its fields names them" do
      assert Wire.answer({422, %{"invalid" => %{"postcode" => "required"}}}) ==
               {:error, {:invalid, %{"postcode" => "required"}}}
    end

    test "refused the person is refused" do
      assert Wire.answer({403, %{"error" => "missing_capability"}}) == {:error, :refused}
    end

    test "of a server failing means field service is not there" do
      assert Wire.answer({503, %{"error" => "not_supplied"}}) == {:error, :unavailable}
    end

    test "of anything else is unexpected, and no outage" do
      assert Wire.answer({404, %{"error" => "not_found"}}) == {:error, {:unexpected, 404}}
      assert Wire.answer({409, %{"error" => "conflict"}}) == {:error, {:unexpected, 409}}
    end
  end
end
