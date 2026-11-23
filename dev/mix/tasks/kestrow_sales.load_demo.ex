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
    * `KESTROW_SALES_ADMINISTRATOR_TOKEN`, of someone with `kestrow-sales.administrator`, who
      names the two;
    * `KESTROW_FIELD_TOKEN`, a credential for `kestrow-field-service` of the person who is Ruth
      Ellison, with its role `kestrow-field-service.sales_coordinator`.

  A credential lives ten minutes: take them just before the load, which takes a minute or two.
  Sent again after a failure, it goes on from the step that failed. `docs/quoting.md`, "Running
  it", says how to take the credentials, and what the load leaves.
  """

  use Boundary, classify_to: KestrowSales
  use Mix.Task

  @impl Mix.Task
  def run([]) do
    Mix.Task.run("compile")
    {:ok, _started} = Application.ensure_all_started(:req)

    config = %{
      sales: address("KESTROW_SALES_URL", "http://localhost:4000"),
      field: address("KESTROW_FIELD_URL", "http://localhost:4100"),
      tokens: %{
        estimator: token!("KESTROW_SALES_ESTIMATOR_TOKEN"),
        engineer: token!("KESTROW_SALES_ENGINEER_TOKEN"),
        administrator: token!("KESTROW_SALES_ADMINISTRATOR_TOKEN"),
        field: token!("KESTROW_FIELD_TOKEN")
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

  defp address(variable, default),
    do: variable |> System.get_env(default) |> String.trim_trailing("/")

  defp token!(variable),
    do: System.get_env(variable) || Mix.raise("give a credential in #{variable}")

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
