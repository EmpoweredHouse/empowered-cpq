defmodule KestrowSales.InquiryReaderLLM.AnswerTest do
  use ExUnit.Case, async: true

  alias KestrowSales.InquiryReaderLLM.Answer

  @text """
  Hi, we’re after about 10 FD30 doors, 926 wide, some with glass.
  Fitting between 11 and 29 January.
  Gary Lund, Site Manager
  """

  test "an answer that holds to the catalogue is the reading, field by field" do
    answer =
      answer(%{
        "quantity" => {10, 50, "about 10"},
        "fire_rating" => {"FD30", 95, "FD30"},
        "width_mm" => {926, 90, "926 wide"},
        "glazing" => {"vision_panel", 40, "some with glass"}
      })

    assert Answer.reading(answer, @text) ==
             {:ok,
              %{
                lines: [
                  %{
                    family: "doorset",
                    fields: [
                      %{attribute: "quantity", value: "10", confidence: 50, source: "about 10"},
                      %{attribute: "fire_rating", value: "FD30", confidence: 95, source: "FD30"},
                      %{attribute: "leaves", value: nil, confidence: 0, source: nil},
                      %{attribute: "width_mm", value: "926", confidence: 90, source: "926 wide"},
                      %{attribute: "height_mm", value: nil, confidence: 0, source: nil},
                      %{
                        attribute: "glazing",
                        value: "vision_panel",
                        confidence: 40,
                        source: "some with glass"
                      },
                      %{attribute: "hardware", value: nil, confidence: 0, source: nil}
                    ]
                  }
                ],
                site_hint: nil,
                needed_by: nil,
                requested_from: ~D[2027-01-11],
                requested_to: ~D[2027-01-29],
                contact_name: "Gary Lund",
                contact_role: "Site Manager"
              }}
  end

  test "a value the catalogue does not have is empty, with confidence 0, and keeps its words" do
    answer =
      answer(%{
        "quantity" => {-10, 95, "about 10"},
        "fire_rating" => {"FD90", 95, "FD30"},
        "leaves" => {"triple", 95, nil},
        "width_mm" => {"926", 90, "926 wide"},
        "height_mm" => {2040.5, 90, nil},
        "glazing" => {true, 90, "some with glass"}
      })

    assert fields(answer) == [
             {"quantity", nil, 0, "about 10"},
             {"fire_rating", nil, 0, "FD30"},
             {"leaves", nil, 0, nil},
             {"width_mm", nil, 0, "926 wide"},
             {"height_mm", nil, 0, nil},
             {"glazing", nil, 0, "some with glass"},
             {"hardware", nil, 0, nil}
           ]
  end

  test "a number too long to be a code is empty, so the reading can be recorded" do
    longest = String.to_integer(String.duplicate("9", 64))

    answer =
      answer(%{
        "quantity" => {longest * 10 + 9, 95, "about 10"},
        "width_mm" => {longest, 90, "926 wide"}
      })

    assert fields(answer) == [
             {"quantity", nil, 0, "about 10"},
             {"fire_rating", nil, 0, nil},
             {"leaves", nil, 0, nil},
             {"width_mm", String.duplicate("9", 64), 90, "926 wide"},
             {"height_mm", nil, 0, nil},
             {"glazing", nil, 0, nil},
             {"hardware", nil, 0, nil}
           ]
  end

  test "a confidence is held between 0 and 100, and a missing one is 0" do
    answer =
      answer(%{
        "quantity" => {10, 140, "about 10"},
        "fire_rating" => {"FD30", -5, "FD30"},
        "width_mm" => {926, 89.6, "926 wide"},
        "glazing" => {"vision_panel", "high", "some with glass"}
      })

    assert Enum.map(fields(answer), &elem(&1, 2)) == [100, 0, 0, 90, 0, 0, 0]
  end

  test "a source the inquiry does not hold as written is found loosely, or left empty" do
    answer =
      answer(%{
        "quantity" => {10, 50, "About  10"},
        "fire_rating" => {"FD30", 95, "We're after about 10 FD30 doors"},
        "width_mm" => {926, 90, "926mm wide"},
        "glazing" => {"vision_panel", 40, "  "}
      })

    assert Enum.map(fields(answer), &elem(&1, 3)) ==
             ["about 10", "we’re after about 10 FD30 doors", nil, nil, nil, nil, nil]
  end

  test "a field the answer leaves out is empty, and one the family does not have is left out" do
    answer = %{
      "lines" => [
        %{
          "family" => "doorset",
          "fields" => %{
            "quantity" => %{"value" => 10},
            "colour" => %{"source" => "red", "value" => "red", "confidence" => 90},
            "hardware" => "panic_bar"
          }
        }
      ]
    }

    assert fields(answer) == [
             {"quantity", "10", 0, nil},
             {"fire_rating", nil, 0, nil},
             {"leaves", nil, 0, nil},
             {"width_mm", nil, 0, nil},
             {"height_mm", nil, 0, nil},
             {"glazing", nil, 0, nil},
             {"hardware", nil, 0, nil}
           ]
  end

  test "a line of a family the catalogue lacks is left out" do
    answer = %{
      "lines" => [
        %{"family" => "window", "fields" => %{}},
        "a doorset",
        hd(answer(%{"quantity" => {10, 50, "about 10"}})["lines"])
      ]
    }

    {:ok, reading} = Answer.reading(answer, @text)

    assert Enum.map(reading.lines, & &1.family) == ["doorset"]
  end

  test "an answer with no line of the catalogue is no reading" do
    answers = [
      %{"lines" => []},
      %{"lines" => [%{"family" => "window", "fields" => %{}}]},
      %{"lines" => "doorset"},
      %{"site" => "Leeds"},
      [],
      "12 doors",
      nil
    ]

    assert Enum.map(answers, &Answer.reading(&1, @text)) ==
             List.duplicate({:error, :no_line}, length(answers))
  end

  test "a date that is not one is empty, and so is a window that ends before it starts" do
    readings =
      for {from, to, by} <- [
            {"2027-01-29", "2027-01-11", "2027-02-30"},
            {"11 January", nil, 20_270_131},
            {"2027-01-11", nil, "2027-01-31"}
          ] do
        {:ok, reading} =
          Answer.reading(
            Map.merge(answer(%{}), %{
              "requested_from" => from,
              "requested_to" => to,
              "needed_by" => by
            }),
            @text
          )

        {reading.requested_from, reading.requested_to, reading.needed_by}
      end

    assert readings == [
             {nil, nil, nil},
             {nil, nil, nil},
             {~D[2027-01-11], nil, ~D[2027-01-31]}
           ]
  end

  test "text the event cannot hold, and a day outside the years 1 to 9999, are empty" do
    {:ok, reading} =
      Answer.reading(
        Map.merge(answer(%{}), %{
          "site" => "Station Hotel\u0000",
          "contact_name" => "Gary\u0000Lund",
          "requested_from" => "0000-01-11",
          "needed_by" => "0000-01-31"
        }),
        @text
      )

    assert {reading.site_hint, reading.contact_name, reading.contact_role, reading.requested_from,
            reading.requested_to, reading.needed_by} ==
             {nil, nil, "Site Manager", nil, ~D[2027-01-29], nil}
  end

  test "the site and who wrote are trimmed, and empty or not words are left out" do
    {:ok, reading} =
      Answer.reading(
        Map.merge(answer(%{}), %{
          "site" => "  Station Hotel, Harrogate HG1 ",
          "contact_name" => "",
          "contact_role" => 42
        }),
        @text
      )

    assert {reading.site_hint, reading.contact_name, reading.contact_role} ==
             {"Station Hotel, Harrogate HG1", nil, nil}
  end

  # Claude's answer, decoded, with one doorset line of the fields given, and the window and the
  # contact of `@text`.
  defp answer(given) do
    fields =
      Map.new(given, fn {attribute, {value, confidence, source}} ->
        {attribute, %{"source" => source, "value" => value, "confidence" => confidence}}
      end)

    %{
      "lines" => [%{"family" => "doorset", "fields" => fields}],
      "site" => nil,
      "requested_from" => "2027-01-11",
      "requested_to" => "2027-01-29",
      "needed_by" => nil,
      "contact_name" => "Gary Lund",
      "contact_role" => "Site Manager"
    }
  end

  defp fields(answer) do
    {:ok, %{lines: [line]}} = Answer.reading(answer, @text)
    Enum.map(line.fields, &{&1.attribute, &1.value, &1.confidence, &1.source})
  end
end
