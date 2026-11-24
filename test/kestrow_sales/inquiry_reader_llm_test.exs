defmodule KestrowSales.InquiryReaderLLMTest do
  use ExUnit.Case, async: true

  use Hammox.Protect,
    module: KestrowSales.InquiryReaderLLM,
    behaviour: KestrowSales.InquiryReader

  import ExUnit.CaptureLog

  alias KestrowSales.{Catalog, Demo, InquiryReaderImpl, InquiryReaderLLM}
  alias KestrowSales.InquiryReaderLLM.Prompt

  @received_on ~D[2026-11-24]
  @recorded "test/fixtures/inquiry_reader_llm/calder_vale.json"

  describe "a reading by Claude" do
    test "reads the demonstration's inquiry as the design shows it" do
      text = Demo.typed_inquiry()

      assert InquiryReaderLLM.read(text, @received_on, claude(&recorded/1)) ==
               {:ok,
                %{
                  lines: [
                    %{
                      family: "doorset",
                      fields: [
                        %{attribute: "quantity", value: "12", confidence: 95, source: "12"},
                        %{
                          attribute: "fire_rating",
                          value: "FD60",
                          confidence: 95,
                          source: "FD60"
                        },
                        %{
                          attribute: "leaves",
                          value: "double",
                          confidence: 95,
                          source: "double-leaf"
                        },
                        %{
                          attribute: "width_mm",
                          value: "1800",
                          confidence: 85,
                          source: "1800 x 2100"
                        },
                        %{
                          attribute: "height_mm",
                          value: "2100",
                          confidence: 85,
                          source: "1800 x 2100"
                        },
                        %{
                          attribute: "glazing",
                          value: "vision_panel_fire_rated",
                          confidence: 90,
                          source: "fire-rated vision panels"
                        },
                        %{
                          attribute: "hardware",
                          value: "panic_bar",
                          confidence: 90,
                          source: "panic bars"
                        }
                      ]
                    }
                  ],
                  site_hint: "Kirkgate Student Residence, Leeds LS2",
                  needed_by: nil,
                  requested_from: ~D[2027-01-11],
                  requested_to: ~D[2027-01-29],
                  contact_name: "Joanne Pryce",
                  contact_role: "Package Manager"
                }}
    end

    test "asks Claude Opus 5.5 with the key, the cached catalogue, the schema and the day received" do
      test = self()
      text = Demo.typed_inquiry()

      {:ok, _reading, _report} =
        InquiryReaderLLM.ask(
          text,
          @received_on,
          claude(fn conn ->
            send(test, {:asked, conn.req_headers, body(conn)})
            recorded(conn)
          end)
        )

      assert_received {:asked, headers, body}

      assert {header(headers, "x-api-key"), header(headers, "anthropic-version"),
              header(headers, "anthropic-beta")} == {"test-key", "2026-10-21", nil}

      assert {body["model"], body["output_config"]["effort"], Map.has_key?(body, "fallbacks")} ==
               {"claude-opus-5-5", "low", false}

      assert body["output_config"]["format"] ==
               %{"type" => "json_schema", "schema" => decoded(Prompt.schema())}

      assert body["system"] == [
               %{
                 "type" => "text",
                 "text" => Prompt.system(),
                 "cache_control" => %{"type" => "ephemeral"}
               }
             ]

      assert body["messages"] == [
               %{
                 "role" => "user",
                 "content" =>
                   "Received on Tuesday 24 November 2026 (2026-11-24).\n\n<inquiry>\n" <>
                     text <> "\n</inquiry>\n"
               }
             ]
    end

    test "says which model read it, how long it took and the tokens it used" do
      assert {:ok, _reading, report} =
               InquiryReaderLLM.ask(
                 Demo.typed_inquiry(),
                 @received_on,
                 claude(&recorded/1)
               )

      assert Map.delete(report, :milliseconds) == %{
               model: "claude-opus-5-5",
               usage: %{input: 214, cache_read: 2163, cache_write: 0, output: 712},
               body: Jason.decode!(File.read!(@recorded))
             }
    end

    test "reads each product the customer counts apart as a line of its own" do
      text = "6 FD30 single doorsets and 4 FD60 double doorsets, all with lever handles."

      answer = %{
        "lines" => [
          line(%{
            "quantity" => {6, 95, "6"},
            "fire_rating" => {"FD30", 95, "FD30"},
            "leaves" => {"single", 95, "single"},
            "hardware" => {"lever", 90, "lever handles"}
          }),
          line(%{
            "quantity" => {4, 95, "4"},
            "fire_rating" => {"FD60", 95, "FD60"},
            "leaves" => {"double", 95, "double"},
            "hardware" => {"lever", 90, "lever handles"}
          })
        ]
      }

      {:ok, reading} = InquiryReaderLLM.read(text, @received_on, claude(answers(answer)))

      assert Enum.map(reading.lines, &values/1) == [
               %{
                 "quantity" => "6",
                 "fire_rating" => "FD30",
                 "leaves" => "single",
                 "width_mm" => nil,
                 "height_mm" => nil,
                 "glazing" => nil,
                 "hardware" => "lever"
               },
               %{
                 "quantity" => "4",
                 "fire_rating" => "FD60",
                 "leaves" => "double",
                 "width_mm" => nil,
                 "height_mm" => nil,
                 "glazing" => nil,
                 "hardware" => "lever"
               }
             ]
    end

    test "dates a window from the day the inquiry was received, which the prompt gives" do
      test = self()
      text = "Fitting from 28 December to 8 January please. Thanks, Dan"

      answer =
        Map.merge(one_line(), %{
          "requested_from" => "2026-12-28",
          "requested_to" => "2027-01-08",
          "contact_name" => "Dan"
        })

      {:ok, reading} =
        InquiryReaderLLM.read(
          text,
          ~D[2026-12-20],
          claude(fn conn ->
            send(test, {:asked, body(conn)})
            Req.Test.json(conn, message(answer))
          end)
        )

      assert_received {:asked, %{"messages" => [%{"content" => asked}]}}

      assert {String.starts_with?(asked, "Received on Sunday 20 December 2026 (2026-12-20)."),
              reading.requested_from, reading.requested_to, reading.contact_name} ==
               {true, ~D[2026-12-28], ~D[2027-01-08], "Dan"}
    end

    test "logs the model, the time and the tokens, never the inquiry or the answer" do
      text = Demo.typed_inquiry()

      # Tests log warnings and worse (`config/test.exs`); only this file calls the reader, and its
      # tests run one at a time.
      Logger.put_module_level(InquiryReaderLLM, :info)
      on_exit(fn -> Logger.delete_module_level(InquiryReaderLLM) end)

      log =
        capture_log([level: :info], fn ->
          InquiryReaderLLM.read(text, @received_on, claude(&recorded/1))
        end)

      assert {log =~ "Inquiry read by claude-opus-5-5", log =~ "2163 read from the cache",
              log =~ "Joanne", log =~ "Kirkgate"} == {true, true, false, false}
    end

    test "logs a model whose name is not a model's id as unnamed" do
      Logger.put_module_level(InquiryReaderLLM, :info)
      on_exit(fn -> Logger.delete_module_level(InquiryReaderLLM) end)
      body = %{message(one_line()) | "model" => "claude\nforged line"}

      log =
        capture_log([level: :info], fn ->
          InquiryReaderLLM.read("12 FD60 doors", @received_on, claude(&Req.Test.json(&1, body)))
        end)

      assert {log =~ "Inquiry read by an unnamed model", log =~ "forged line"} == {true, false}
    end
  end

  describe "when Claude gives no reading" do
    test "reads by phrases, whatever the failure, and says why" do
      text = Demo.typed_inquiry()
      by_phrases = InquiryReaderImpl.read(text, @received_on)

      failures = [
        {&Req.Test.transport_error(&1, :timeout), :timeout},
        {&Req.Test.transport_error(&1, :econnrefused), :unreachable},
        {&status(&1, 429), {:status, 429, anthropic_error()}},
        {&status(&1, 500), {:status, 500, anthropic_error()}},
        {&status(&1, 529), {:status, 529, anthropic_error()}},
        {&status(&1, 401), {:status, 401, anthropic_error()}},
        {&Req.Test.json(&1, %{message(one_line()) | "stop_reason" => "refusal"}), :refusal},
        {&Req.Test.json(&1, %{message(one_line()) | "stop_reason" => "max_tokens"}), :max_tokens},
        {&Req.Test.text(&1, "<html>Bad gateway</html>"), :not_json},
        {&broken_json(&1, 200), :not_json},
        {&broken_json(&1, 401), {:status, 401, %{}}},
        {&status(&1, 400, %{"type" => 5, "message" => %{}}), {:status, 400, %{}}},
        {&Req.Test.json(&1, text_message("{\"lines\": [")), :not_json},
        {&Req.Test.json(&1, message(%{"lines" => []})), :no_line},
        {&Req.Test.json(&1, message(%{"lines" => [%{"family" => "window", "fields" => %{}}]})),
         :no_line}
      ]

      read =
        for {serve, _failure} <- failures do
          {asked, _log} =
            with_log(fn ->
              {InquiryReaderLLM.ask(text, @received_on, claude(serve)),
               InquiryReaderLLM.read(text, @received_on, claude(serve))}
            end)

          asked
        end

      assert read ==
               Enum.map(failures, fn {_serve, failure} -> {{:error, failure}, by_phrases} end)
    end

    test "reads by phrases when the call raises, exits or throws, and leaves its caller no exit" do
      # The effect's job traps exits, and fails on a crash left in its mailbox; a normal exit is
      # nothing to it.
      Process.flag(:trap_exit, true)
      text = Demo.typed_inquiry()

      breaks = [
        {fn _conn -> raise "the stub broke" end, RuntimeError},
        {fn _conn -> exit(:the_stub_broke) end, :exit},
        {fn _conn -> throw(:the_stub_broke) end, :throw}
      ]

      read =
        for {break, _what} <- breaks do
          {read, log} =
            with_log(fn ->
              {InquiryReaderLLM.ask(text, @received_on, claude(break)),
               InquiryReaderLLM.read(text, @received_on, claude(break))}
            end)

          {read, level(log), crashes()}
        end

      assert read ==
               Enum.map(breaks, fn {_break, what} ->
                 {{{:error, {:raised, what}}, InquiryReaderImpl.read(text, @received_on)},
                  "error", []}
               end)
    end

    test "gives up at the deadline, reads by phrases, and leaves its caller no exit" do
      Process.flag(:trap_exit, true)
      text = Demo.typed_inquiry()

      slow = fn conn ->
        Process.sleep(500)
        recorded(conn)
      end

      late = claude(slow) ++ [deadline: 20]

      {read, _log} =
        with_log(fn ->
          {InquiryReaderLLM.ask(text, @received_on, late),
           InquiryReaderLLM.read(text, @received_on, late)}
        end)

      assert {read, crashes()} ==
               {{{:error, :timeout}, InquiryReaderImpl.read(text, @received_on)}, []}
    end

    test "logs the kind of failure and Anthropic's error type, never the inquiry or its message" do
      text = Demo.typed_inquiry()

      logged =
        for {serve, _status} <- [
              {&status(&1, 429), 429},
              {&status(&1, 401), 401},
              {&status(&1, 400, %{"type" => "a\nforged line", "message" => "Joanne"}), 400}
            ] do
          capture_log(fn -> InquiryReaderLLM.read(text, @received_on, claude(serve)) end)
        end

      assert Enum.map(logged, &{level(&1), &1 =~ "Joanne"}) ==
               [{"warning", false}, {"error", false}, {"error", false}]

      assert Enum.map(logged, &Regex.run(~r/Anthropic answered [^):]*/, &1)) == [
               ["Anthropic answered 429, api_error"],
               ["Anthropic answered 401, api_error"],
               ["Anthropic answered 400"]
             ]
    end

    test "reads by phrases without a key, and calls no one" do
      text = Demo.typed_inquiry()
      never = [api_key: nil, req: [plug: fn _conn -> flunk("Claude was called") end]]

      assert {InquiryReaderLLM.read(text, @received_on, never), read(text, @received_on)} ==
               {InquiryReaderImpl.read(text, @received_on),
                InquiryReaderImpl.read(text, @received_on)}
    end
  end

  test "the schema names only the catalogue's families, fields and options, and whole numbers" do
    %{"properties" => %{"lines" => %{"items" => doorset}}} = decoded(Prompt.schema())
    fields = doorset["properties"]["fields"]["properties"]
    value = &get_in(fields, [&1, "properties", "value"])

    assert {doorset["properties"]["family"], fields |> Map.keys() |> Enum.sort(),
            value.("glazing"), value.("width_mm"), value.("quantity")} ==
             {%{"type" => "string", "const" => "doorset"}, Enum.sort(Catalog.fields("doorset")),
              %{
                "type" => "string",
                "enum" => [
                  "none",
                  "vision_panel",
                  "vision_panel_standard",
                  "vision_panel_fire_rated",
                  ""
                ]
              }, %{"type" => ["integer", "null"]}, %{"type" => ["integer", "null"]}}
  end

  # Anthropic refuses, with a 400, a schema of more than 16 parameters of a union type or more
  # than 24 optional ones.
  test "the schema stays within the limits structured outputs set" do
    schema = decoded(Prompt.schema())

    assert {unions(schema) <= 16, optional(schema)} == {true, []}
  end

  defp claude(serve), do: [api_key: "test-key", req: [plug: serve]]

  # The level of the reader's own line: a capture holds what other processes log meanwhile too.
  defp level(log) do
    with [_line, level] <- Regex.run(~r/\[(\w+)\] Claude read no inquiry/, log), do: level
  end

  # The exits a linked process left the test, trapping exits, other than a normal one.
  defp crashes do
    receive do
      {:EXIT, _process, :normal} -> crashes()
      {:EXIT, _process, reason} -> [reason | crashes()]
    after
      0 -> []
    end
  end

  # Calder Vale's answer, in Anthropic's shape: written by hand until the smoke task records one.
  defp recorded(conn) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(200, File.read!(@recorded))
  end

  defp answers(answer), do: &Req.Test.json(&1, message(answer))

  # JSON by its type, which does not decode.
  defp broken_json(conn, status) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(status, "{\"lines\": [")
  end

  defp status(conn, status, error \\ anthropic_error()) do
    conn
    |> Plug.Conn.put_status(status)
    |> Req.Test.json(%{"type" => "error", "error" => error})
  end

  # Its message names the customer, which the log must never hold.
  defp anthropic_error, do: %{"type" => "api_error", "message" => "Joanne's request failed"}

  defp message(answer), do: text_message(Jason.encode!(answer))

  defp text_message(text) do
    %{
      "model" => "claude-opus-5-5",
      "stop_reason" => "end_turn",
      "content" => [%{"type" => "text", "text" => text}],
      "usage" => %{"input_tokens" => 10, "output_tokens" => 10}
    }
  end

  defp one_line, do: %{"lines" => [line(%{"quantity" => {12, 95, "12"}})]}

  defp line(given) do
    fields =
      Map.new(given, fn {attribute, {value, confidence, source}} ->
        {attribute, %{"source" => source, "value" => value, "confidence" => confidence}}
      end)

    %{"family" => "doorset", "fields" => fields}
  end

  defp values(line), do: Map.new(line.fields, &{&1.attribute, &1.value})

  defp body(conn) do
    {:ok, body, _conn} = Plug.Conn.read_body(conn)
    Jason.decode!(body)
  end

  defp header(headers, name), do: Enum.find_value(headers, fn {k, v} -> k == name && v end)

  defp decoded(schema), do: schema |> Jason.encode!() |> Jason.decode!()

  # The parameters of a union type in a schema: an `anyOf`, or a type array.
  defp unions(%{} = schema) do
    own = if Map.has_key?(schema, "anyOf") or is_list(schema["type"]), do: 1, else: 0
    own + (schema |> Map.values() |> Enum.map(&unions/1) |> Enum.sum())
  end

  defp unions(list) when is_list(list), do: list |> Enum.map(&unions/1) |> Enum.sum()
  defp unions(_other), do: 0

  # The properties an object of the schema does not require.
  defp optional(%{} = schema) do
    own =
      Map.keys(Map.get(schema, "properties", %{})) -- Map.get(schema, "required", [])

    own ++ (schema |> Map.values() |> Enum.flat_map(&optional/1))
  end

  defp optional(list) when is_list(list), do: Enum.flat_map(list, &optional/1)
  defp optional(_other), do: []
end
