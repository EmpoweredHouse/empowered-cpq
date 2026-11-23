defmodule KestrowSalesWeb.PeopleApiTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowSalesWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  @person "5f3c9a1e-2d4b-4c6a-9e8f-1a2b3c4d5e6f"

  test "every entry point refuses a credential without its capability", %{conn: conn} do
    assert_every_entry_refuses([KestrowSales.Contracts.People], %{
      "kestrow-sales.name_person" =>
        &post_json(conn, &1, "/api/commands/kestrow-sales.name_person", %{
          person_id: @person,
          full_name: "Ruth Ellison"
        }),
      "kestrow-sales.people" => &people(conn, &1)
    })
  end

  test "an administrator names a person, and an estimator reads the name", %{conn: conn} do
    administrator = credential("u-administrator", ["kestrow-sales.name_person"])
    estimator = credential("u-estimator", ["kestrow-sales.people"])

    for name <- ["Ruth Elison", "Ruth Ellison"] do
      assert post_json(conn, administrator, "/api/commands/kestrow-sales.name_person", %{
               person_id: @person,
               full_name: name
             }).status == 200
    end

    assert %{"rows" => [%{"person_id" => @person, "full_name" => "Ruth Ellison"}]} =
             conn |> people(estimator) |> json_response(200)
  end

  defp people(conn, token) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> get("/api/queries/kestrow-sales.people")
  end

  defp post_json(conn, token, path, fields) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("content-type", "application/json")
    |> post(path, Jason.encode!(fields))
  end
end
