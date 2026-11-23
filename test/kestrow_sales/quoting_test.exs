defmodule KestrowSales.QuotingTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSales.DataCase, async: false
  use EhOsContract.Auth.Testing

  import Hammox

  alias EhOsContract.Auth.Session
  alias EhOsContract.Testing
  alias KestrowSales.Quoting

  @estimator [
    "kestrow-sales.receive_inquiry",
    "kestrow-sales.correct_line",
    "kestrow-sales.request_information",
    "kestrow-sales.confirm_site_details",
    "kestrow-sales.record_installation_estimate",
    "kestrow-sales.send_quote",
    "kestrow-sales.record_customer_acceptance",
    "kestrow-sales.record_customer_decline",
    "kestrow-sales.record_handover",
    "kestrow-sales.pipeline",
    "kestrow-sales.quote_detail"
  ]

  @received_at ~U[2026-11-24 08:40:00Z]

  @engineer ["kestrow-sales.approve_line", "kestrow-sales.pipeline", "kestrow-sales.quote_detail"]

  setup do
    # The first drain is the deploy: what the log held before it is history.
    Testing.drain()
    session = signed_in("u-estimator", @estimator)
    {:ok, actor} = Session.actor(session)
    %{session: session, actor: actor}
  end

  describe "an inquiry, read" do
    test "full and standard, is priced without a person, the rules adding what fire doors need",
         %{actor: actor} do
      quote_id = received(actor, build(:leeds_inquiry))

      {:ok, quote} = Quoting.quote_detail(actor, quote_id)
      [line] = quote.lines

      assert {quote.status, quote.site_hint, quote.needed_by} ==
               {:priced, "Leeds", ~D[2027-01-31]}

      assert line.progress == :priced
      assert line.evaluation.reasons == []
      assert quote.total == line.evaluation.line_price

      assert setting(line, "glazing") == {"vision_panel_fire_rated", :rule}
      assert setting(line, "height_mm") == {"2040", :default}
      assert sku_quantity(line, "DS-SEAL-INT") == 2
      assert sku_quantity(line, "DS-CLOSER-CERT") == 2
      assert sku_quantity(line, "DS-VP-FIRE") == 2
      assert line.evaluation.required_qualifications == ["fire_door_installer"]
    end

    test "vague, goes to an estimator with questions for the customer", %{actor: actor} do
      quote_id = received(actor, build(:vague_inquiry))

      {:ok, quote} = Quoting.quote_detail(actor, quote_id)
      [line] = quote.lines

      assert {quote.status, line.progress} == {:in_review, :with_estimator}

      assert Enum.map(line.evaluation.reasons, &{&1.kind, &1.attribute}) == [
               {:uncertain, "quantity"},
               {:missing, "fire_rating"},
               {:missing, "leaves"},
               {:missing, "width_mm"},
               {:uncertain, "glazing"}
             ]

      assert Enum.all?(line.evaluation.reasons, &is_binary(&1.question))
    end

    test "only non-standard, goes to an engineer, whose approval prices it", %{actor: actor} do
      quote_id = received(actor, build(:plant_room_inquiry))
      {:ok, %{lines: [line]} = quote} = Quoting.quote_detail(actor, quote_id)

      assert {quote.status, line.progress} == {:in_review, :with_engineer}

      assert line.evaluation.reasons == [
               %KestrowSales.Domain.Values.Reason{
                 kind: :non_standard,
                 attribute: "width_mm",
                 rule: "fd60_single_width"
               }
             ]

      {:ok, engineer} = Session.actor(signed_in("u-engineer", @engineer))
      command(engineer, "approve_line", %{"quote_id" => quote_id, "line_id" => line.line_id})

      assert {:ok, %{status: :priced, total: total}} = Quoting.quote_detail(actor, quote_id)
      assert total == line.evaluation.line_price
    end

    test "an estimator's answer is checked by the same rules, and prices the line", %{
      actor: actor
    } do
      quote_id = received(actor, build(:vague_inquiry))

      corrections = [
        %{"attribute" => "quantity", "value" => "10"},
        %{"attribute" => "fire_rating", "value" => "FD30"},
        %{"attribute" => "leaves", "value" => "single"},
        %{"attribute" => "width_mm", "value" => "926"},
        %{"attribute" => "glazing", "value" => "vision_panel"}
      ]

      command(actor, "correct_line", %{
        "quote_id" => quote_id,
        "line_id" => "line-1",
        "corrections" => corrections
      })

      {:ok, %{lines: [line]} = quote} = Quoting.quote_detail(actor, quote_id)

      assert {quote.status, line.progress} == {:priced, :priced}
      assert setting(line, "glazing") == {"vision_panel_fire_rated", :rule}
      assert setting(line, "fire_rating") == {"FD30", :estimator}
    end
  end

  describe "the installation estimate" do
    test "asks field service for what the lines need, and records its answer", %{
      actor: actor,
      session: session
    } do
      quote_id = priced_with_site(actor)
      estimate = build(:installation_estimate)

      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, fn ^session, request ->
        # 12 doorsets of 395 minutes each is 79 crew hours; the FD60 core's 21 days are the longest.
        assert request == build(:estimate_request)

        {:ok, estimate}
      end)

      assert Quoting.estimate_installation(actor, session, quote_id) == {:ok, estimate}

      assert {:ok, quote} = Quoting.quote_detail(actor, quote_id)

      assert {quote.earliest_start, quote.estimated_end, quote.limited_by,
              quote.qualified_installers} ==
               {estimate.earliest_start, estimate.estimated_end, estimate.limited_by,
                estimate.qualified_installers}
    end

    test "is not asked for a quote that is not priced", %{actor: actor, session: session} do
      quote_id = received(actor, build(:vague_inquiry))
      command(actor, "confirm_site_details", Map.put(build(:site_details), "quote_id", quote_id))
      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, 0, fn _, _ -> :ok end)

      assert Quoting.estimate_installation(actor, session, quote_id) == {:error, :not_priced}
    end

    test "is not asked for by someone who may not record it", %{actor: actor} do
      quote_id = priced_with_site(actor)
      session = signed_in("u-engineer", @engineer)
      {:ok, engineer} = Session.actor(session)
      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, 0, fn _, _ -> :ok end)

      assert Quoting.estimate_installation(engineer, session, quote_id) ==
               {:error, :missing_capability}
    end

    test "is not asked for before the site is confirmed", %{actor: actor, session: session} do
      quote_id = received(actor, build(:leeds_inquiry))
      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, 0, fn _, _ -> :ok end)

      assert Quoting.estimate_installation(actor, session, quote_id) ==
               {:error, :site_not_confirmed}
    end
  end

  describe "an acceptance" do
    test "hands the quote over to field service as its order", %{actor: actor, session: session} do
      quote_id = sent(actor, session)

      expect(KestrowSales.FieldServiceMock, :accept_order, fn ^session, order ->
        send(self(), {:order, order})
        :ok
      end)

      assert {:ok, order_id} = Quoting.record_acceptance(actor, session, quote_id)
      assert_received {:order, order}

      assert {order.order_id, order.quote_reference, order.postcode} ==
               {order_id, "KS-" <> String.upcase(String.slice(quote_id, -8, 8)),
                build(:site_details)["postcode"]}

      [line] = order.lines

      assert {line.product_label, line.quantity, hd(line.configuration)} ==
               {"Doorset", 12, %{attribute: "fire_rating", value: "FD60"}}

      assert %{sku: "DS-SEAL-INT", label: "Intumescent seal and smoke brush set, per leaf"} =
               Enum.find(line.components, &(&1.sku == "DS-SEAL-INT"))

      assert {:ok, %{status: :handed_over, handover: :handed_over, order_id: ^order_id}} =
               Quoting.quote_detail(actor, quote_id)
    end

    test "that field service does not take stays pending, and a retry hands it over", %{
      actor: actor,
      session: session
    } do
      quote_id = sent(actor, session)
      expect(KestrowSales.FieldServiceMock, :accept_order, fn _, _ -> {:error, :unavailable} end)

      assert Quoting.record_acceptance(actor, session, quote_id) ==
               {:error, {:handover_pending, :unavailable}}

      assert {:ok, %{status: :accepted, handover: :pending, order_id: order_id}} =
               Quoting.quote_detail(actor, quote_id)

      expect(KestrowSales.FieldServiceMock, :accept_order, fn _, %{order_id: ^order_id} -> :ok end)

      assert Quoting.hand_over(actor, session, quote_id) == {:ok, order_id}
    end
  end

  test "an acceptance is not recorded by someone who could not hand the quote over", %{
    actor: actor,
    session: session
  } do
    quote_id = sent(actor, session)

    acceptor_session =
      signed_in("u-acceptor", [
        "kestrow-sales.record_customer_acceptance",
        "kestrow-sales.quote_detail"
      ])

    {:ok, acceptor} = Session.actor(acceptor_session)
    expect(KestrowSales.FieldServiceMock, :accept_order, 0, fn _, _ -> :ok end)

    assert Quoting.record_acceptance(acceptor, acceptor_session, quote_id) ==
             {:error, :missing_capability}

    assert {:ok, %{status: :sent}} = Quoting.quote_detail(actor, quote_id)
  end

  test "a quote is handed over only by someone who may record the handover", %{
    actor: actor,
    session: session
  } do
    quote_id = sent(actor, session)
    expect(KestrowSales.FieldServiceMock, :accept_order, fn _, _ -> {:error, :unavailable} end)

    {:error, {:handover_pending, :unavailable}} =
      Quoting.record_acceptance(actor, session, quote_id)

    engineer_session = signed_in("u-engineer", @engineer)
    {:ok, engineer} = Session.actor(engineer_session)
    expect(KestrowSales.FieldServiceMock, :accept_order, 0, fn _, _ -> :ok end)

    assert Quoting.hand_over(engineer, engineer_session, quote_id) ==
             {:error, :missing_capability}
  end

  test "a quote sent is valid for 14 days, the day it is sent the first", %{
    actor: actor,
    session: session
  } do
    {:ok, quote} = Quoting.quote_detail(actor, sent(actor, session))

    assert quote.valid_until == Date.add(DateTime.to_date(quote.sent_at), 13)
  end

  test "an order names what a newer catalogue no longer has by its id" do
    need = build(:component_need, sku: "DS-RETIRED")
    line = build(:quote_line)
    line = %{line | evaluation: %{line.evaluation | family: "door", components: [need]}}
    quote = build(:accepted_quote, lines: [line])

    assert Quoting.order(quote) == %{
             order_id: quote.order_id,
             quote_reference: quote.reference,
             customer_name: quote.customer_name,
             site_address: quote.site_address,
             postcode: quote.postcode,
             requested_from: quote.requested_from,
             requested_to: quote.requested_to,
             lines: [
               %{
                 line_id: line.line_id,
                 product_label: "door",
                 configuration: [],
                 quantity: line.evaluation.quantity,
                 components: [
                   %{
                     sku: "DS-RETIRED",
                     label: "DS-RETIRED",
                     quantity: need.quantity,
                     lead_days: need.lead_days
                   }
                 ],
                 required_qualifications: line.evaluation.required_qualifications,
                 install_minutes_per_unit: line.evaluation.install_minutes_per_unit
               }
             ]
           }
  end

  test "an order's progress is read from field service, never kept here", %{
    actor: actor,
    session: session
  } do
    quote_id = sent(actor, session)
    expect(KestrowSales.FieldServiceMock, :accept_order, fn _, _ -> :ok end)
    {:ok, order_id} = Quoting.record_acceptance(actor, session, quote_id)
    status = build(:order_status)

    expect(KestrowSales.FieldServiceMock, :order_status, fn ^session, ^order_id ->
      {:ok, status}
    end)

    assert Quoting.order_status(actor, session, quote_id) == {:ok, status}
  end

  test "quotes received within a minute under time-ordered ids get references of their own", %{
    actor: actor
  } do
    references =
      for id <- ["019ab2c4-7e10-7a3b-9c4d-5e6f7a8b9c01", "019ab2c4-7e10-7f2e-8d1c-0b9a8f7e6d02"] do
        {:ok, ^id} = Quoting.receive_inquiry(actor, id, build(:leeds_inquiry))
        {:ok, quote} = Quoting.quote_detail(actor, id)
        quote.reference
      end

    assert Enum.uniq(references) == references
  end

  test "the pipeline lists the quotes of a status", %{actor: actor} do
    priced = received(actor, build(:leeds_inquiry))
    in_review = received(actor, build(:vague_inquiry))

    assert {:ok, [%{quote_id: ^in_review}]} = Quoting.pipeline(actor, :in_review)
    assert {:ok, rows} = Quoting.pipeline(actor)
    assert rows |> Enum.map(& &1.quote_id) |> Enum.sort() == Enum.sort([priced, in_review])
  end

  # Received on a day of its own, so "by the end of January" reads the same next year too.
  defp received(actor, params) do
    quote_id = Ecto.UUID.generate()

    {:ok, ^quote_id} =
      EhOsContract.Clock.at(@received_at, fn ->
        Quoting.receive_inquiry(actor, quote_id, params)
      end)

    Testing.drain()
    quote_id
  end

  defp priced_with_site(actor) do
    quote_id = received(actor, build(:leeds_inquiry))

    command(actor, "confirm_site_details", Map.put(build(:site_details), "quote_id", quote_id))

    quote_id
  end

  defp sent(actor, session) do
    quote_id = priced_with_site(actor)

    stub(KestrowSales.FieldServiceMock, :estimate_installation_window, fn _, _ ->
      {:ok, build(:installation_estimate)}
    end)

    {:ok, _estimate} = Quoting.estimate_installation(actor, session, quote_id)
    command(actor, "send_quote", %{"quote_id" => quote_id})
    quote_id
  end

  defp command(actor, name, fields) do
    {:ok, _receipt} =
      EhOsContract.call({:command, "kestrow-sales.#{name}"}, fields, actor: actor)
  end

  defp signed_in(subject, capabilities),
    do: %{Session.session_key() => sign_in(subject, capabilities)}

  defp setting(line, attribute) do
    setting = Enum.find(line.evaluation.configuration, &(&1.attribute == attribute))
    {setting.value, setting.origin}
  end

  defp sku_quantity(line, sku),
    do: Enum.find_value(line.evaluation.components, &(&1.sku == sku && &1.quantity))
end
