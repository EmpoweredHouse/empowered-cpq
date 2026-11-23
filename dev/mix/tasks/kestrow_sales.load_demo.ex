defmodule Mix.Tasks.KestrowSales.LoadDemo do
  @shortdoc "Loads the Sales design's demonstration into an installation through /api"
  @moduledoc """
  Loads the Sales design's demonstration into a fresh installation of `kestrow-sales` through
  its `/api`, as the people the story names, and hands KQ-0129 over to `kestrow-field-service`
  (`KestrowSales.DemoLoad`). It prints each step, then the pipeline it leaves.

      mix kestrow_sales.load_demo

  It reads, from the environment, never the command line, which a shell keeps:

    * `KESTROW_SALES_URL`, the address of `kestrow-sales`, `http://localhost:4000` by default;
    * `KESTROW_FIELD_URL`, the address of `kestrow-field-service`, `http://localhost:4100` by
      default;
    * `KESTROW_SALES_ESTIMATOR_TOKEN`, a credential for `kestrow-sales` of the person who is Ruth
      Ellison, with the role `kestrow-sales.estimator`;
    * `KESTROW_SALES_ENGINEER_TOKEN`, of the person who is Tom Hadley, `kestrow-sales.engineer`;
    * `KESTROW_FIELD_TOKEN`, a credential for `kestrow-field-service` of the person who is Ruth
      Ellison, with its role `kestrow-field-service.sales_coordinator`.

  **On this computer** the credentials are optional: against an application on `localhost` in
  the development mode, it signs Ruth Ellison and Tom Hadley in itself, under each development
  directory's ids, with the token the application printed when it started:
  `EH_OS_CONTRACT_DEV_TOKEN` for `kestrow-sales`, `KESTROW_FIELD_DEV_TOKEN` for field service.
  With no credential for field service at all, KQ-0129's handover is recorded with the story's
  number, KO-0091, as an estimator may at `/api`.

  An address other than this computer's must be `https://`. A credential lives ten minutes:
  take them just before the load, which takes a minute or two. Sent again after a failure, it
  goes on from the step that failed. `docs/quoting.md`, "Loading the demonstration", says how to
  take the credentials, and what the load leaves.
  """

  use Boundary, classify_to: KestrowSales
  use Mix.Task

  # The development directory's Ruth Ellison and Tom Hadley (`config/dev.exs`, docs/people.md).
  @ruth "5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0001"
  @tom "5e1a7c3b-2f4d-4e6a-9b8c-0d1e2f3a0002"
  # Field service's development directory names Ruth Ellison under an id of its own; on an
  # installation EHOS gives one person one id.
  @field_ruth "6f1c2a90-4e7b-4d21-8c3a-5e9d00000003"

  @local ["localhost", "127.0.0.1", "::1"]

  @impl Mix.Task
  def run([]) do
    Mix.Task.run("compile")
    {:ok, _started} = Application.ensure_all_started(:req)

    sales = address!("KESTROW_SALES_URL", "http://localhost:4000")
    field = address!("KESTROW_FIELD_URL", "http://localhost:4100")
    sales_dev = System.get_env("EH_OS_CONTRACT_DEV_TOKEN")
    field_dev = System.get_env("KESTROW_FIELD_DEV_TOKEN")

    field_token =
      token(
        "KESTROW_FIELD_TOKEN",
        field,
        field_dev,
        @field_ruth,
        "kestrow-field-service.sales_coordinator"
      )

    config = %{
      sales: sales,
      field: field_token && field,
      tokens: %{
        estimator:
          token!(
            "KESTROW_SALES_ESTIMATOR_TOKEN",
            sales,
            sales_dev,
            @ruth,
            "kestrow-sales.estimator"
          ),
        engineer:
          token!("KESTROW_SALES_ENGINEER_TOKEN", sales, sales_dev, @tom, "kestrow-sales.engineer"),
        field: field_token
      },
      req: [retry: false, receive_timeout: 30_000],
      wait: fn -> Process.sleep(250) end
    }

    case KestrowSales.DemoLoad.run(config, fn said -> Mix.shell().info(said) end) do
      {:ok, pipeline} -> Enum.each(pipeline, fn quote -> Mix.shell().info(line(quote)) end)
      {:error, reason} -> Mix.raise("the load stopped: #{inspect(reason)}")
    end
  end

  def run(_args), do: Mix.raise("mix kestrow_sales.load_demo takes no arguments")

  # Credentials go only to this computer in plain HTTP, and anywhere else only over HTTPS.
  defp address!(variable, default) do
    address = variable |> System.get_env(default) |> String.trim_trailing("/")

    case URI.parse(address) do
      %URI{scheme: "https"} -> address
      %URI{scheme: "http", host: host} when host in @local -> address
      _other -> Mix.raise("#{variable} must be https://, or http:// on this computer")
    end
  end

  defp token!(variable, address, dev_token, subject, actor) do
    token(variable, address, dev_token, subject, actor) ||
      Mix.raise(
        "give a credential in #{variable}, or, against an application on this computer, " <>
          "the token it printed in its development mode"
      )
  end

  # The credential the environment gives, else one the application on this computer signs in
  # its development mode, else none.
  defp token(variable, address, dev_token, subject, actor) do
    case {System.get_env(variable), dev_token, local?(address)} do
      {token, _dev, _local} when is_binary(token) and token != "" ->
        token

      {_none, dev, true} when is_binary(dev) and dev != "" ->
        signed_in(address, dev, subject, actor)

      _none ->
        nil
    end
  end

  defp local?(address), do: URI.parse(address).host in @local

  defp signed_in(address, dev_token, subject, actor) do
    case Req.post(address <> "/dev/credential",
           json: %{subject: subject, actors: [actor], scopes: %{}},
           headers: [{"x-dev-sign-in-token", dev_token}],
           retry: false,
           redirect: false
         ) do
      {:ok, %Req.Response{status: 200, body: %{"credential" => credential}}} ->
        credential

      {:ok, %Req.Response{status: status}} ->
        Mix.raise("#{address} refused a development credential for #{actor}, with #{status}")

      {:error, exception} ->
        Mix.raise("no application answered at #{address}: #{Exception.message(exception)}")
    end
  end

  defp line(quote) do
    Enum.join(
      [
        quote["reference"],
        quote["customer_name"],
        quote["status"],
        quote["route"] || "-",
        pounds(quote["total"]),
        quote["order_reference"] || ""
      ],
      " | "
    )
  end

  defp pounds(nil), do: "-"

  defp pounds(pence),
    do: "£" <> :erlang.float_to_binary(pence / 100, decimals: 2)
end
