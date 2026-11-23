defmodule KestrowSales.CatalogTest do
  use ExUnit.Case, async: true

  alias KestrowSales.Catalog
  alias KestrowSales.Catalog.Loader

  @moduletag :tmp_dir

  test "the catalogue offers the doorset, with its quantity and six attributes" do
    assert Catalog.fields("doorset") ==
             ~w(quantity fire_rating leaves width_mm height_mm glazing hardware)

    assert Catalog.family("doorset").label == "Doorset"
    assert Enum.count(Catalog.family("doorset").rules) == 13
  end

  test "the catalogue says every number in it is fictional" do
    notice =
      "priv/catalog/doorsets.json" |> File.read!() |> Jason.decode!() |> Map.fetch!("notice")

    assert notice =~ "FICTIONAL"
  end

  describe "a catalogue that contradicts itself is refused" do
    test "a part naming no component", %{tmp_dir: dir} do
      assert_raise ArgumentError, "the catalogue has no valid component DS-NOWHERE", fn ->
        load(
          dir,
          &put_in(
            &1,
            ["families", Access.at(0), "rules", Access.at(0), "adds", Access.at(0), "sku"],
            "DS-NOWHERE"
          )
        )
      end
    end

    test "a rule naming no option", %{tmp_dir: dir} do
      assert_raise ArgumentError, ~r/no valid option FD90 of fire_rating/, fn ->
        load(
          dir,
          &put_in(&1, ["families", Access.at(0), "rules", Access.at(0), "when"], %{
            "fire_rating" => ["FD90"]
          })
        )
      end
    end

    test "a labour rule without its minutes", %{tmp_dir: dir} do
      assert_raise ArgumentError,
                   "the catalogue has no valid minutes of fd60_double_setting_out",
                   fn ->
                     load(dir, fn json ->
                       update_in(json, ["families", Access.at(0), "rules"], fn rules ->
                         Enum.map(
                           rules,
                           &if(&1["type"] == "labour", do: Map.delete(&1, "minutes"), else: &1)
                         )
                       end)
                     end)
                   end
    end

    test "a default that is no option", %{tmp_dir: dir} do
      assert_raise ArgumentError, "the catalogue has no valid default of hardware", fn ->
        load(
          dir,
          &put_in(&1, ["families", Access.at(0), "attributes", Access.at(5), "default"], "knob")
        )
      end
    end
  end

  defp load(dir, change) do
    path = Path.join(dir, "catalog.json")
    json = "priv/catalog/doorsets.json" |> File.read!() |> Jason.decode!() |> change.()
    File.write!(path, Jason.encode!(json))
    Loader.load!(path)
  end
end
