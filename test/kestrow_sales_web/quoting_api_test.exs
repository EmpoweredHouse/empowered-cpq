defmodule KestrowSalesWeb.QuotingApiTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  alias EhOsContract.Testing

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

  @engineer ["kestrow-sales.approve_line", "kestrow-sales.reject_line"]

  setup %{conn: conn} do
    # The first drain is the deploy: what the log held before it is history.
    Testing.drain()
    %{conn: conn, estimator: credential("u-estimator", @estimator)}
  end

  test "every entry point refuses a credential without its capability", %{conn: conn} do
    quote = %{quote_id: "q-1"}
    line = Map.put(quote, :line_id, "line-1")

    assert_every_entry_refuses([KestrowSales.Contracts.Quoting], %{
      "kestrow-sales.receive_inquiry" =>
        &command(conn, &1, "receive_inquiry", Map.merge(quote, build(:leeds_inquiry))),
      "kestrow-sales.inquiry_read" =>
        &record(conn, &1, "inquiry_read", Map.put(quote, :lines, [])),
      "kestrow-sales.correct_line" =>
        &command(conn, &1, "correct_line", Map.put(line, :corrections, [])),
      "kestrow-sales.request_information" =>
        &command(conn, &1, "request_information", Map.put(quote, :questions, ["?"])),
      "kestrow-sales.approve_line" => &command(conn, &1, "approve_line", line),
      "kestrow-sales.reject_line" => &command(conn, &1, "reject_line", line),
      "kestrow-sales.confirm_site_details" =>
        &command(conn, &1, "confirm_site_details", Map.merge(quote, build(:site_details))),
      "kestrow-sales.record_installation_estimate" =>
        &command(
          conn,
          &1,
          "record_installation_estimate",
          Map.merge(quote, build(:installation_estimate))
        ),
      "kestrow-sales.send_quote" => &command(conn, &1, "send_quote", quote),
      "kestrow-sales.record_customer_acceptance" =>
        &command(conn, &1, "record_customer_acceptance", Map.put(quote, :order_id, "o-1")),
      "kestrow-sales.record_customer_decline" =>
        &command(conn, &1, "record_customer_decline", quote),
      "kestrow-sales.record_handover" =>
        &command(conn, &1, "record_handover", Map.put(quote, :order_id, "o-1")),
      "kestrow-sales.pipeline" => &query(conn, &1, "pipeline", %{}),
      "kestrow-sales.quote_detail" => &query(conn, &1, "quote_detail", quote)
    })
  end

  test "an estimator takes an inquiry from receipt to a handover recorded by hand", %{
    conn: conn,
    estimator: token
  } do
    id = received(conn, token, build(:leeds_inquiry))

    for {name, fields} <- [
          {"confirm_site_details", build(:site_details)},
          {"record_installation_estimate", build(:installation_estimate)},
          {"send_quote", %{}},
          {"record_customer_acceptance", %{order_id: "9a7d2c40-5e1b-4f3a-8c6d-2b1e0f9a8c01"}},
          {"record_handover", %{order_id: "9a7d2c40-5e1b-4f3a-8c6d-2b1e0f9a8c01"}}
        ] do
      assert command(conn, token, name, Map.put(fields, :quote_id, id)).status == 200, name
    end

    %{"row" => quote} =
      conn |> query(token, "quote_detail", %{quote_id: id}) |> json_response(200)

    assert {quote["status"], quote["read_by"],
            Enum.map(
              ~w(read_at site_confirmed_at estimated_at handed_over_at),
              &is_binary(quote[&1])
            )} ==
             {"handed_over", "reading_assistant", [true, true, true, true]}

    assert %{"rows" => [%{"quote_id" => ^id}]} =
             conn |> query(token, "pipeline", %{status: "handed_over"}) |> json_response(200)
  end

  test "an estimator asks the customer, answers the line, and records a decline", %{
    conn: conn,
    estimator: token
  } do
    id = received(conn, token, build(:vague_inquiry))

    corrections = [
      %{attribute: "quantity", value: "10"},
      %{attribute: "fire_rating", value: "none"},
      %{attribute: "leaves", value: "single"},
      %{attribute: "width_mm", value: "926"},
      %{attribute: "glazing", value: "none"}
    ]

    for {name, fields} <- [
          {"request_information", %{questions: ["What fire rating do the doors need?"]}},
          {"correct_line", %{line_id: "line-1", corrections: corrections}},
          {"confirm_site_details", build(:site_details)},
          {"record_installation_estimate", build(:installation_estimate)},
          {"send_quote", %{}},
          {"record_customer_decline", %{note: "Went elsewhere"}}
        ] do
      assert command(conn, token, name, Map.put(fields, :quote_id, id)).status == 200, name
    end

    assert %{"row" => %{"status" => "declined", "decline_note" => "Went elsewhere"}} =
             conn |> query(token, "quote_detail", %{quote_id: id}) |> json_response(200)
  end

  test "an engineer approves one non-standard line and rejects another", %{
    conn: conn,
    estimator: token
  } do
    engineer = credential("u-engineer", @engineer)
    approved = received(conn, token, build(:plant_room_inquiry))
    rejected = received(conn, token, build(:plant_room_inquiry))

    assert command(conn, engineer, "approve_line", %{quote_id: approved, line_id: "line-1"}).status ==
             200

    assert command(conn, engineer, "reject_line", %{
             quote_id: rejected,
             line_id: "line-1",
             note: "Not at 1150 in FD60"
           }).status == 200

    decisions =
      for id <- [approved, rejected] do
        %{"row" => %{"lines" => [line]}} =
          conn |> query(token, "quote_detail", %{quote_id: id}) |> json_response(200)

        {line["decision"], line["decision_note"], line["decided_by"],
         is_binary(line["decided_at"])}
      end

    assert decisions == [
             {"approved", nil, "u-engineer", true},
             {"rejected", "Not at 1150 in FD60", "u-engineer", true}
           ]
  end

  test "an estimator fills an inquiry by hand when the reader could not read it", %{
    conn: conn,
    estimator: token
  } do
    id = Ecto.UUID.generate()

    assert command(conn, token, "receive_inquiry", Map.put(build(:leeds_inquiry), :quote_id, id)).status ==
             200

    fields = [%{attribute: "quantity", value: "2", confidence: 100, given_by: "estimator"}]
    lines = [%{line_id: "line-1", family: "doorset", fields: fields}]

    assert record(conn, token, "inquiry_read", %{quote_id: id, lines: lines}).status == 200

    assert %{"row" => %{"status" => "in_review", "read_by" => "estimator"}} =
             conn |> query(token, "quote_detail", %{quote_id: id}) |> json_response(200)
  end

  test "a reading by hand that gives two lines one id keeps both lines", %{
    conn: conn,
    estimator: token
  } do
    id = Ecto.UUID.generate()

    assert command(conn, token, "receive_inquiry", Map.put(build(:leeds_inquiry), :quote_id, id)).status ==
             200

    fields = [%{attribute: "quantity", value: "2", confidence: 100, given_by: "estimator"}]
    line = %{line_id: "line-1", family: "doorset", fields: fields}

    assert record(conn, token, "inquiry_read", %{quote_id: id, lines: [line, line]}).status == 200

    %{"row" => %{"lines" => lines}} =
      conn |> query(token, "quote_detail", %{quote_id: id}) |> json_response(200)

    assert Enum.map(lines, & &1["line_id"]) == ["line-1", "line-2"]
  end

  test "a call without a credential is refused", %{conn: conn} do
    assert %{status: 401} = post(conn, "/api/commands/kestrow-sales.receive_inquiry", %{})
  end

  defp received(conn, token, inquiry) do
    id = Ecto.UUID.generate()
    assert command(conn, token, "receive_inquiry", Map.put(inquiry, :quote_id, id)).status == 200
    Testing.drain()
    id
  end

  defp command(conn, token, name, fields),
    do: post_json(conn, token, "/api/commands/kestrow-sales.#{name}", fields)

  defp record(conn, token, name, fields),
    do: post_json(conn, token, "/api/records/kestrow-sales.#{name}", fields)

  defp query(conn, token, name, params) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> get("/api/queries/kestrow-sales.#{name}", params)
  end

  defp post_json(conn, token, path, fields) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("content-type", "application/json")
    |> post(path, Jason.encode!(fields))
  end
end
