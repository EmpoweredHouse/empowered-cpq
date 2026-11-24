defmodule KestrowSales.InquiryReaderTest do
  use ExUnit.Case, async: true

  use Hammox.Protect,
    module: KestrowSales.InquiryReaderImpl,
    behaviour: KestrowSales.InquiryReader

  import KestrowSales.Factories

  @received_on ~D[2026-11-24]

  test "a full inquiry is read field by field, with the words each came from" do
    {:ok, reading} = read(build(:leeds_inquiry)["raw_text"], @received_on)

    assert reading.site_hint == "Leeds"
    assert reading.needed_by == ~D[2027-01-31]

    assert values(reading) == %{
             "quantity" => {"12", 95, "12"},
             "fire_rating" => {"FD60", 95, "FD60"},
             "leaves" => {"double", 95, "double-leaf"},
             "width_mm" => {"1800", 90, "1800 wide"},
             "height_mm" => {nil, 0, nil},
             "glazing" => {"vision_panel", 90, "vision panels"},
             "hardware" => {"panic_bar", 90, "panic bars"}
           }
  end

  test "a vague inquiry is read with little confidence, and what it does not say is left empty" do
    {:ok, reading} = read(build(:vague_inquiry)["raw_text"], @received_on)

    assert values(reading) == %{
             "quantity" => {"10", 50, "about 10"},
             "fire_rating" => {nil, 0, "fire doors"},
             "leaves" => {nil, 0, nil},
             "width_mm" => {nil, 0, "standard size"},
             "height_mm" => {nil, 0, nil},
             "glazing" => {"vision_panel", 40, "some with glass"},
             "hardware" => {nil, 0, nil}
           }
  end

  test "one doorset asked for in the singular is read as one" do
    {:ok, reading} = read(build(:plant_room_inquiry)["raw_text"], @received_on)

    assert {values(reading)["quantity"], values(reading)["width_mm"], reading.site_hint} ==
             {{"1", 80, "an"}, {"1150", 90, "1150 wide"}, "Sheffield"}
  end

  test "a count is read before the doors it counts, and the number of FD 30 as its rating" do
    read =
      for text <- [
            "4 FD 30 doors",
            "4 FD-30 doors",
            "4 FD30 doors",
            "4no. FD30 doorsets",
            "4no FD30 doorsets",
            "4nr FD30 doors",
            "4 x FD60 doors",
            "an FD 30 door"
          ] do
        {:ok, reading} = read(text, @received_on)
        {elem(values(reading)["quantity"], 0), elem(values(reading)["fire_rating"], 0)}
      end

    assert read == [
             {"4", "FD30"},
             {"4", "FD30"},
             {"4", "FD30"},
             {"4", "FD30"},
             {"4", "FD30"},
             {"4", "FD30"},
             {"4", "FD60"},
             {"1", "FD30"}
           ]
  end

  test "an inquiry that says there is no glass is read as none, however it says it" do
    read =
      for text <- [
            "4 FD30 doors, non-glazed",
            "4 FD30 doors, unglazed",
            "4 FD30 doors, non glazed",
            "6 FD30 doorsets without vision panels",
            "4 FD30 doors, no vision panel",
            "4 FD30 doors, solid",
            "4 FD30 doors, solid core, with vision panels"
          ] do
        {:ok, reading} = read(text, @received_on)
        elem(values(reading)["glazing"], 0)
      end

    assert read == ["none", "none", "none", "none", "none", "none", "vision_panel"]
  end

  test "an email that says everything is read whole: its line, its site, its window, who wrote it" do
    text = """
    Hello,

    We need 16 new FD30 classroom doors at Derby Road Academy, Derby DE1: single leaf, 926 wide, \
    standard height, each with a fire-rated vision panel and lever handles.

    Could they go in over February half term, 15–19 February?

    Thanks,
    Nadia Brooks
    Estates Manager, Trentside Schools Trust
    """

    {:ok, reading} = read(text, @received_on)

    assert {Map.new(values(reading), fn {attribute, {value, _, _}} -> {attribute, value} end),
            reading.site_hint, reading.requested_from, reading.requested_to, reading.contact_name} ==
             {%{
                "quantity" => "16",
                "fire_rating" => "FD30",
                "leaves" => "single",
                "width_mm" => "926",
                "height_mm" => nil,
                "glazing" => "vision_panel_fire_rated",
                "hardware" => "lever"
              }, "Derby Road Academy, Derby DE1", ~D[2027-02-15], ~D[2027-02-19], "Nadia Brooks"}
  end

  test "single doorsets are single leaves, and 1–12 February is a window" do
    {:ok, reading} =
      read("Please quote 6 x FD60 single doorsets, fitted 1–12 February 2027.", @received_on)

    assert {elem(values(reading)["leaves"], 0), reading.requested_from, reading.requested_to} ==
             {"single", ~D[2027-02-01], ~D[2027-02-12]}
  end

  test "an inquiry that says glass and no glass is read as some with glass, for a person" do
    read =
      for text <- [
            "10 FD30 doors, some glazed, some non-glazed",
            "8 FD30 doors: 4 with vision panels, 4 without vision panels"
          ] do
        {:ok, reading} = read(text, @received_on)
        Tuple.delete_at(values(reading)["glazing"], 2)
      end

    assert read == [{"vision_panel", 40}, {"vision_panel", 40}]
  end

  test "ordinary words are no site, window or count" do
    read =
      for text <- [
            "Hi Tom, Need FD30 doorsets",
            "Floors 1 and 2 may need vision panels",
            "Levels 2-3 may need FD60 doors",
            "826 x 2040 no fire rating needed, quantity 12",
            "Unit 2 no fire doors there now, need 6 FD30 doors"
          ] do
        {:ok, reading} = read(text, @received_on)
        {reading.site_hint, reading.requested_from, elem(values(reading)["quantity"], 0)}
      end

    assert read == [
             {nil, nil, nil},
             {nil, nil, nil},
             {nil, nil, nil},
             {nil, nil, nil},
             {nil, nil, "6"}
           ]
  end

  test "a site is read on its own line, with every part before its postcode" do
    sites =
      for text <- [
            "Hello\nKirkgate Student Residence, Leeds LS2, 12 FD60 doors",
            "9 FD60 doors for Kelham Island Lofts, Alma Street, Sheffield S3?"
          ] do
        {:ok, reading} = read(text, @received_on)
        reading.site_hint
      end

    assert sites == [
             "Kirkgate Student Residence, Leeds LS2",
             "Kelham Island Lofts, Alma Street, Sheffield S3"
           ]
  end

  test "the contact is read from a sign-off with no comma, and the role under the name" do
    contacts =
      for text <- [
            "12 FD30 doors in Feb if poss. Cheers Dean",
            "12 FD30 doors.\nThanks Joanne Pryce",
            "12 FD30 doors.\n\nThanks,\nJoanne Pryce\nPackage Manager, Calder Vale Construction Ltd",
            "12 FD30 doors.\nThanks In Advance\nJohn Smith",
            "12 FD30 doors.\nThanks,\nJoanne Pryce\nSent from my iPhone"
          ] do
        {:ok, reading} = read(text, @received_on)
        {reading.contact_name, reading.contact_role}
      end

    assert contacts == [
             {"Dean", nil},
             {"Joanne Pryce", nil},
             {"Joanne Pryce", "Package Manager"},
             {nil, nil},
             {"Joanne Pryce", nil}
           ]
  end

  test "the window asked for, and who wrote the inquiry, are read where it says them" do
    {:ok, reading} =
      read(
        "12 FD30 single doorsets, installed between 11 and 29 January 2027 please. " <>
          "Kind regards, Joanne Pryce",
        @received_on
      )

    assert {reading.requested_from, reading.requested_to, reading.contact_name} ==
             {~D[2027-01-11], ~D[2027-01-29], "Joanne Pryce"}
  end

  test "a window across the new year starts in the year before it ends" do
    {:ok, reading} = read("Fitting from 28 December to 8 January. Thanks, Dan", @received_on)

    assert {reading.requested_from, reading.requested_to, reading.contact_name} ==
             {~D[2026-12-28], ~D[2027-01-08], "Dan"}
  end

  test "a window's start without its month is in the month that puts it before the end" do
    windows =
      for text <- [
            "Fitting between 28 and 3 March, please.",
            "From 11 January 2027 to 29 January 2027."
          ] do
        {:ok, reading} = read(text, @received_on)
        {reading.requested_from, reading.requested_to}
      end

    assert windows == [{~D[2027-02-28], ~D[2027-03-03]}, {~D[2027-01-11], ~D[2027-01-29]}]
  end

  test "the contact is the name after a sign-off, not the sentence after a thank-you" do
    contacts =
      for text <- [
            "Thank you. We need 12 FD30 doorsets, 926 wide. Thanks!",
            "Thanks! Looking for 12 FD60 doors asap",
            "12 FD30 doors. Kind regards, Sean O'Brien",
            "12 FD30 doors.\nRegards,\nRonan McDonald\nSite manager"
          ] do
        {:ok, reading} = read(text, @received_on)
        reading.contact_name
      end

    assert contacts == [nil, nil, "Sean O'Brien", "Ronan McDonald"]
  end

  test "a day that does not exist is no window" do
    {:ok, reading} = read("Between 30 and 31 February, please.", @received_on)

    assert {reading.requested_from, reading.requested_to} == {nil, nil}
  end

  test "a month already past is next year's" do
    {:ok, reading} = read("Needed by the end of March, please.", ~D[2026-11-24])

    assert reading.needed_by == ~D[2027-03-31]
  end

  test "an inquiry with nothing it recognises is still one doorset line, every field empty" do
    {:ok,
     %{
       lines: [line],
       site_hint: nil,
       needed_by: nil,
       requested_from: nil,
       requested_to: nil,
       contact_name: nil,
       contact_role: nil
     }} = read("Please call me back.", @received_on)

    assert line.family == "doorset"
    assert Enum.all?(line.fields, &(&1.value == nil))
  end

  defp values(%{lines: [line]}),
    do: Map.new(line.fields, &{&1.attribute, {&1.value, &1.confidence, &1.source}})
end
