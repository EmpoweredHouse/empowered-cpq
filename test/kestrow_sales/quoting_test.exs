defmodule KestrowSales.QuotingTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSales.DataCase, async: false
  use EhOsContract.Auth.Testing

  import Hammox

  alias EhOsContract.Auth.Session
  alias EhOsContract.Testing
  alias KestrowSales.Quoting
  alias KestrowSales.Quoting.References

  @estimator [
    "kestrow-sales.receive_inquiry",
    "kestrow-sales.inquiry_read",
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

  # What the customer of the vague inquiry answered.
  @vague_answers [
    %{"attribute" => "quantity", "value" => "10"},
    %{"attribute" => "fire_rating", "value" => "FD30"},
    %{"attribute" => "leaves", "value" => "single"},
    %{"attribute" => "width_mm", "value" => "926"},
    %{"attribute" => "glazing", "value" => "vision_panel"}
  ]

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

      assert {quote.status, quote.site_hint, quote.needed_by, quote.route} ==
               {:priced, "Leeds", ~D[2027-01-31], :auto}

      assert {is_struct(quote.priced_at, DateTime), quote.information_requested_at} == {true, nil}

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

      assert {quote.status, line.progress, quote.route, quote.priced_at} ==
               {:in_review, :with_estimator, :estimator, nil}

      assert line.referred_with == line.evaluation.reasons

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

      assert {:ok, %{status: :priced, total: total, route: :engineer}} =
               Quoting.quote_detail(actor, quote_id)

      assert total == line.evaluation.line_price
    end

    test "an approval goes when the line goes to an engineer again", %{actor: actor} do
      quote_id = received(actor, build(:plant_room_inquiry))
      {:ok, engineer} = Session.actor(signed_in("u-engineer", @engineer))
      command(engineer, "approve_line", %{"quote_id" => quote_id, "line_id" => "line-1"})

      command(actor, "correct_line", %{
        "quote_id" => quote_id,
        "line_id" => "line-1",
        "corrections" => [%{"attribute" => "width_mm", "value" => "1160"}]
      })

      {:ok, %{lines: [line]}} = Quoting.quote_detail(actor, quote_id)
      assert {line.progress, line.decision, line.decided_by} == {:with_engineer, nil, nil}
    end

    test "an estimator's answer is checked by the same rules, and prices the line", %{
      actor: actor
    } do
      quote_id = received(actor, build(:vague_inquiry))

      command(actor, "correct_line", %{
        "quote_id" => quote_id,
        "line_id" => "line-1",
        "corrections" => @vague_answers
      })

      {:ok, %{lines: [line]} = quote} = Quoting.quote_detail(actor, quote_id)

      assert {quote.status, line.progress, quote.route} == {:priced, :priced, :estimator}

      assert Enum.map(line.referred_with, & &1.kind) ==
               [:uncertain, :missing, :missing, :missing, :uncertain]

      assert setting(line, "glazing") == {"vision_panel_fire_rated", :rule}
      assert setting(line, "fire_rating") == {"FD30", :estimator}
    end
  end

  describe "a preview of a correction" do
    test "says what the rules would make of the line, and records nothing", %{actor: actor} do
      quote_id = received(actor, build(:vague_inquiry))
      {:ok, quote} = Quoting.quote_detail(actor, quote_id)

      assert {:ok, evaluation} = Quoting.preview_line(quote, "line-1", form(@vague_answers))
      assert {evaluation.reasons, evaluation.line_price != nil} == {[], true}
      assert Quoting.quote_detail(actor, quote_id) == {:ok, quote}
    end

    test "with a blank value clears the field, as a correction would", %{actor: actor} do
      {:ok, quote} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))

      previews =
        for blank <- ["", "  "] do
          {:ok, evaluation} =
            Quoting.preview_line(
              quote,
              "line-1",
              form([%{"attribute" => "width_mm", "value" => blank}])
            )

          Enum.map(evaluation.reasons, &{&1.kind, &1.attribute})
        end

      assert previews == [[{:missing, "width_mm"}], [{:missing, "width_mm"}]]
    end

    test "of a value correct_line would not take answers the form with its error", %{actor: actor} do
      {:ok, quote} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))

      assert {:error, %Ecto.Changeset{valid?: false}} =
               Quoting.preview_line(
                 quote,
                 "line-1",
                 form([%{"attribute" => "fire_rating", "value" => "FD 30"}])
               )
    end

    test "of a line the quote does not have, or of a field the product does not have, is refused",
         %{actor: actor} do
      {:ok, quote} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))

      assert {Quoting.preview_line(quote, "line-9", form(@vague_answers)),
              Quoting.preview_line(
                quote,
                "line-1",
                form([%{"attribute" => "colour", "value" => "red"}])
              )} ==
               {{:error, :not_found}, {:error, :corrects_known_fields}}
    end

    test "of a quote already sent is refused, as correct_line refuses it", %{actor: actor} do
      {:ok, quote} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))

      assert Quoting.preview_line(%{quote | status: :sent}, "line-1", form(@vague_answers)) ==
               {:error, :open_until_sent}
    end
  end

  test "an estimate asked before another estimator changed the site is not recorded", %{
    actor: actor,
    session: session
  } do
    quote_id = priced_with_site(actor)

    expect(KestrowSales.FieldServiceMock, :estimate_installation_window, fn _session, _request ->
      site = Map.merge(build(:site_details), %{"quote_id" => quote_id, "postcode" => "LS9 8AG"})
      command(actor, "confirm_site_details", site)
      {:ok, build(:installation_estimate)}
    end)

    assert {:error, %EhOsContract.Rejection{invariant: :estimated_for_the_details_asked}} =
             Quoting.estimate_installation(actor, session, quote_id)

    assert {:ok, %{earliest_start: nil, postcode: "LS9 8AG"}} =
             Quoting.quote_detail(actor, quote_id)
  end

  test "an estimate's time goes with the estimate when the site is confirmed again", %{
    actor: actor,
    session: session
  } do
    quote_id = priced_with_site(actor)

    stub(KestrowSales.FieldServiceMock, :estimate_installation_window, fn _, _ ->
      {:ok, build(:installation_estimate)}
    end)

    {:ok, _estimate} = Quoting.estimate_installation(actor, session, quote_id)
    command(actor, "confirm_site_details", Map.put(build(:site_details), "quote_id", quote_id))

    {:ok, quote} = Quoting.quote_detail(actor, quote_id)
    assert {quote.earliest_start, quote.estimated_at} == {nil, nil}
  end

  test "an estimator records a reading by hand, which the quote checks as any", %{actor: actor} do
    quote_id = Ecto.UUID.generate()
    {:ok, ^quote_id} = Quoting.receive_inquiry(actor, quote_id, build(:leeds_inquiry))

    field = %{
      "attribute" => "quantity",
      "value" => "2",
      "confidence" => "100",
      "given_by" => "estimator"
    }

    line = %{"line_id" => "line-1", "family" => "doorset", "fields" => %{"0" => field}}

    assert {:ok, _receipt} =
             Quoting.record_reading(actor, quote_id, %{"lines" => %{"0" => line}})

    {:ok, quote} = Quoting.quote_detail(actor, quote_id)
    assert {quote.status, quote.read_by, quote.route} == {:in_review, :estimator, :estimator}

    assert Quoting.record_reading(actor, quote_id, %{"lines" => %{"0" => line}}) ==
             {:error, :already_read}
  end

  test "a quote an estimator read by hand counts through an estimator, though priced at once", %{
    actor: actor
  } do
    quote_id = Ecto.UUID.generate()
    {:ok, ^quote_id} = Quoting.receive_inquiry(actor, quote_id, build(:leeds_inquiry))

    fields =
      [{"quantity", "12"}, {"fire_rating", "FD60"}, {"leaves", "double"}, {"width_mm", "1800"}]
      |> Enum.with_index()
      |> Map.new(fn {{attribute, value}, index} ->
        {"#{index}",
         %{
           "attribute" => attribute,
           "value" => value,
           "confidence" => "100",
           "given_by" => "estimator"
         }}
      end)

    line = %{"line_id" => "line-1", "family" => "doorset", "fields" => fields}
    {:ok, _receipt} = Quoting.record_reading(actor, quote_id, %{"lines" => %{"0" => line}})

    assert {:ok, %{status: :priced, route: :estimator}} = Quoting.quote_detail(actor, quote_id)
  end

  test "the dashboard's weeks count this week's quotes", %{actor: actor} do
    received(actor, build(:leeds_inquiry))
    received(actor, build(:vague_inquiry))
    stub(KestrowSales.ClockMock, :now, fn -> DateTime.add(@received_at, 1, :hour) end)

    assert {:ok, [week]} = Quoting.weeks(actor, DateTime.to_date(@received_at))

    assert {week.week, week.received, week.without_a_person, week.through_estimator} ==
             {Date.beginning_of_week(DateTime.to_date(@received_at)), 2, 1, 1}
  end

  test "a quote sent after midnight in London summer time is valid from London's day", %{
    actor: actor,
    session: session
  } do
    quote_id = priced_with_site(actor)

    stub(KestrowSales.FieldServiceMock, :estimate_installation_window, fn _, _ ->
      {:ok, build(:installation_estimate)}
    end)

    {:ok, _estimate} = Quoting.estimate_installation(actor, session, quote_id)

    EhOsContract.Clock.at(~U[2027-06-01 23:30:00Z], fn ->
      command(actor, "send_quote", %{"quote_id" => quote_id})
    end)

    # 00:30 on 2 June in London: valid through 15 June, the day before it lapses.
    assert {:ok, %{valid_until: ~D[2027-06-15]}} = Quoting.quote_detail(actor, quote_id)
  end

  test "an inquiry received after midnight in London summer time is read on London's day", %{
    actor: actor
  } do
    quote_id = Ecto.UUID.generate()
    params = Map.put(build(:leeds_inquiry), "raw_text", "12 FD30 doors, by the end of June.")

    EhOsContract.Clock.at(~U[2027-06-30 23:30:00Z], fn ->
      {:ok, ^quote_id} = Quoting.receive_inquiry(actor, quote_id, params)
    end)

    Testing.drain()

    # 00:30 on 1 July in London: the end of June next is a year away.
    assert {:ok, %{needed_by: ~D[2028-06-30]}} = Quoting.quote_detail(actor, quote_id)
  end

  test "the pipeline answers a page, newest first, and the next from where it stopped", %{
    actor: actor
  } do
    [oldest, middle, newest] =
      for hours <- [3, 2, 1] do
        quote_id = Ecto.UUID.generate()

        EhOsContract.Clock.at(DateTime.add(@received_at, -hours, :hour), fn ->
          {:ok, ^quote_id} = Quoting.receive_inquiry(actor, quote_id, build(:leeds_inquiry))
        end)

        quote_id
      end

    {:ok, first} = Quoting.pipeline(actor, nil, limit: 2)
    {:ok, next} = Quoting.pipeline(actor, nil, limit: 2, before: List.last(first).received_at)

    assert {Enum.map(first, & &1.quote_id), Enum.map(next, & &1.quote_id)} ==
             {[newest, middle], [oldest]}
  end

  test "the dashboard's weeks read only the quotes their weeks can count", %{actor: actor} do
    long_ago = Ecto.UUID.generate()

    EhOsContract.Clock.at(~U[2026-09-01 09:00:00Z], fn ->
      {:ok, ^long_ago} = Quoting.receive_inquiry(actor, long_ago, build(:leeds_inquiry))
    end)

    recent = received(actor, build(:leeds_inquiry))
    since = DateTime.to_iso8601(DateTime.add(@received_at, -1, :day))

    {:ok, read} =
      EhOsContract.call({:query, "kestrow-sales.pipeline"}, %{"since" => since}, actor: actor)

    assert Enum.map(read, & &1.quote_id) == [recent]
  end

  test "the dashboard's weeks go back two years at most", %{actor: actor} do
    stub(KestrowSales.ClockMock, :now, fn -> @received_at end)
    today = DateTime.to_date(@received_at)

    earliest = today |> Date.beginning_of_week(:monday) |> Date.add(-7 * 104)

    assert {:ok, weeks} = Quoting.weeks(actor, earliest)
    assert length(weeks) == 105

    assert {Quoting.weeks(actor, Date.add(earliest, -1)), Quoting.weeks(actor, ~D[0001-01-01])} ==
             {{:error, :too_far_back}, {:error, :too_far_back}}
  end

  describe "the installation estimate" do
    test "asks field service for what the lines need, and records its answer", %{
      actor: actor,
      session: session
    } do
      quote_id = priced_with_site(actor)
      estimate = build(:installation_estimate)

      expect(KestrowSales.FieldServiceMock, :estimate_installation_window, fn ^session, request ->
        # 12 doorsets of 480 minutes each is 96 crew hours; the FD60 core's 21 days are the longest.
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
    test "hands the quote over to field service as its order, under field service's number", %{
      actor: actor,
      session: session
    } do
      quote_id = sent(actor, session)
      status = build(:order_status)

      expect(KestrowSales.FieldServiceMock, :accept_order, fn ^session, order ->
        send(self(), {:order, order})
        :ok
      end)

      expect(KestrowSales.FieldServiceMock, :order_status, fn ^session, _order_id ->
        {:ok, status}
      end)

      assert {:ok, order_id} = Quoting.record_acceptance(actor, session, quote_id)
      assert_received {:order, order}
      {:ok, quote} = Quoting.quote_detail(actor, quote_id)

      assert {order.order_id, order.quote_reference, order.postcode} ==
               {order_id, quote.reference, build(:site_details)["postcode"]}

      [line] = order.lines

      assert {line.product_label, line.quantity, hd(line.configuration)} ==
               {"Doorset", 12, %{attribute: "fire_rating", value: "FD60"}}

      assert %{sku: "DS-SEAL-INT", label: "Intumescent seal and smoke brush set, per leaf"} =
               Enum.find(line.components, &(&1.sku == "DS-SEAL-INT"))

      assert {quote.status, quote.handover, quote.order_id, quote.order_reference} ==
               {:handed_over, :handed_over, order_id, status.order_reference}
    end

    test "is recorded without field service's number when it does not say one now", %{
      actor: actor,
      session: session
    } do
      quote_id = sent(actor, session)
      expect(KestrowSales.FieldServiceMock, :accept_order, fn _, _ -> :ok end)
      expect(KestrowSales.FieldServiceMock, :order_status, fn _, _ -> {:error, :unavailable} end)

      assert {:ok, _order_id} = Quoting.record_acceptance(actor, session, quote_id)

      assert {:ok, %{status: :handed_over, order_reference: nil}} =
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

      expect(KestrowSales.FieldServiceMock, :order_status, fn _, _ ->
        {:ok, build(:order_status)}
      end)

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

  test "an order sends the labels its lines were checked with, whatever the catalogue says now" do
    need = build(:component_need, label: "Intumescent seal set, as sold in 2026")
    line = build(:quote_line)

    line = %{
      line
      | evaluation: %{line.evaluation | product_label: "Doorset (2026)", components: [need]}
    }

    %{lines: [sent]} = Quoting.order(build(:accepted_quote, lines: [line]))

    assert {sent.product_label, Enum.map(sent.components, & &1.label)} ==
             {"Doorset (2026)", ["Intumescent seal set, as sold in 2026"]}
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
    status = build(:order_status)
    expect(KestrowSales.FieldServiceMock, :accept_order, fn _, _ -> :ok end)

    expect(KestrowSales.FieldServiceMock, :order_status, 2, fn ^session, _order_id ->
      {:ok, status}
    end)

    {:ok, _order_id} = Quoting.record_acceptance(actor, session, quote_id)

    assert Quoting.order_status(actor, session, quote_id) == {:ok, status}
  end

  test "inquiries get the next references of the sequence, from its first number", %{
    actor: actor
  } do
    references =
      for _inquiry <- 1..2 do
        {:ok, quote} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))
        quote.reference
      end

    assert references == sequence(2)
  end

  test "a form sent twice takes one reference", %{actor: actor} do
    quote_id = Ecto.UUID.generate()

    for _send <- 1..2,
        do: {:ok, ^quote_id} = Quoting.receive_inquiry(actor, quote_id, build(:leeds_inquiry))

    {:ok, other} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))
    {:ok, quote} = Quoting.quote_detail(actor, quote_id)

    assert [quote.reference, other.reference] == sequence(2)
  end

  test "a refused inquiry keeps the number it took", %{actor: actor} do
    quote_id = received(actor, build(:leeds_inquiry))

    assert {:error, %EhOsContract.Rejection{invariant: :received_once}} =
             EhOsContract.call(
               {:command, "kestrow-sales.receive_inquiry"},
               Map.put(build(:leeds_inquiry), "quote_id", quote_id),
               actor: actor
             )

    {:ok, quote} = Quoting.quote_detail(actor, quote_id)
    {:ok, next} = Quoting.quote_detail(actor, received(actor, build(:leeds_inquiry)))

    assert [quote.reference, next.reference] == sequence(3) |> List.delete_at(1)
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

  # The rows of a correction form, as `inputs_for` sends them: a map from each row's index.
  defp form(rows),
    do: %{"corrections" => rows |> Enum.with_index() |> Map.new(fn {row, i} -> {"#{i}", row} end)}

  # The first `count` references the sequence gives under the application's configuration.
  defp sequence(count) do
    config = Application.fetch_env!(:kestrow_sales, References)

    0
    |> Stream.iterate(&References.following(&1, config))
    |> Enum.slice(1, count)
    |> Enum.map(&References.reference/1)
  end
end
