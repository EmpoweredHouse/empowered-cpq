defmodule Mix.Tasks.KestrowSales.ReadInquiry do
  @shortdoc "Reads an inquiry with Claude, as the inquiry reader does, and prints what it read"
  @moduledoc """
  Reads an inquiry with Claude, for real, as `KestrowSales.InquiryReaderLLM` does, and prints the
  reading, the model that answered, how long it took, and the tokens it used with what they cost.
  It never reads by phrases: a failure is printed by its kind, and the task exits with 1.

      mix kestrow_sales.read_inquiry --demo
      mix kestrow_sales.read_inquiry path/to/inquiry.txt --received 2026-11-24
      mix kestrow_sales.read_inquiry --story

  It calls Anthropic with the key in `ANTHROPIC_API_KEY`, which whoever runs it sets in their own
  shell, and sends Anthropic the inquiry's text.

    * `--demo` reads Calder Vale's inquiry, which the presenter types
      (`KestrowSales.Demo.typed_inquiry/0`); a path reads the text of that file.
    * `--received` is the day the inquiry arrived, as an ISO date; today, London's, by default.
    * `--deadline` gives the call that many milliseconds instead of the reader's 12,000, to see
      how long Claude takes where it takes longer.
    * `--record PATH` writes Anthropic's whole answer to `PATH`: the answer
      `test/kestrow_sales/inquiry_reader_llm_test.exs` reads is
      `test/fixtures/inquiry_reader_llm/calder_vale.json`, written by hand until it is recorded. It holds the words Claude quoted from
      the inquiry, so record only an inquiry that is made up, as the demonstration's are.
    * `--story` reads every inquiry of the demonstration's story (`KestrowSales.Demo`) on the
      day it is received there, with Claude and with phrases, and prints where the two differ: a
      value, a confidence on the other side of the catalogue's `min_confidence`, the number of
      lines, the site, the window or who wrote. The story's later steps were written for the
      phrase reader's readings, so a difference may change the pipeline, or stop
      `mix kestrow_sales.load_demo`, where an installation reads with Claude.

  The prices it counts with are Anthropic's for Claude Opus 5.5 on 24 November 2026.
  """

  use Boundary, classify_to: KestrowSales
  use Mix.Task

  alias KestrowSales.{Catalog, Clock, Demo, InquiryReaderImpl, InquiryReaderLLM}

  # US dollars per million tokens: input, a read from the cache, a write to it (five minutes), and
  # output.
  @prices %{input: 4.0, cache_read: 0.2, cache_write: 5.0, output: 20.0}

  @switches [
    demo: :boolean,
    story: :boolean,
    received: :string,
    deadline: :integer,
    record: :string
  ]

  @impl Mix.Task
  def run(args) do
    {options, paths} = OptionParser.parse!(args, strict: @switches)
    Mix.Task.run("compile")
    Mix.Task.run("app.config")
    {:ok, _started} = Application.ensure_all_started([:req, :tz])

    calling = [api_key: key!(), deadline: Keyword.get(options, :deadline, 12_000)]

    case {options[:story], options[:demo], paths} do
      {true, _demo, []} -> story(calling)
      {_story, true, []} -> one(Demo.typed_inquiry(), received(options), calling, options)
      {_story, _demo, [path]} -> one(File.read!(path), received(options), calling, options)
      _other -> Mix.raise("Give --demo, --story or the path of one inquiry: mix help #{task()}")
    end
  end

  defp one(text, received_on, calling, options) do
    case InquiryReaderLLM.ask(text, received_on, calling) do
      {:ok, reading, report} ->
        print(reading)
        Mix.shell().info(usage(report))
        if path = options[:record], do: record(path, report.body)

      {:error, failure} ->
        Mix.raise("Claude gave no reading: #{inspect(failure)}")
    end
  end

  defp story(calling) do
    results =
      for %{command: {"receive_inquiry", params}} = step <- Demo.steps() do
        received_on = Clock.date(step.at)
        text = params["raw_text"]
        {:ok, by_phrases} = InquiryReaderImpl.read(text, received_on)
        label = "#{String.replace_suffix(step.key, "-received", "")} (#{params["customer_name"]})"

        case InquiryReaderLLM.ask(text, received_on, calling) do
          {:ok, by_claude, report} ->
            Mix.shell().info(compared(label, by_phrases, by_claude))
            {:ok, report}

          {:error, failure} ->
            Mix.shell().error("#{label}: Claude gave no reading, #{inspect(failure)}")
            {:error, failure}
        end
      end

    reports = for {:ok, report} <- results, do: report
    Mix.shell().info("\n#{length(reports)} read in all: #{total(reports)}")

    if length(reports) < length(results),
      do: Mix.raise("Claude gave no reading of #{length(results) - length(reports)} inquiries")
  end

  defp key! do
    case System.get_env("ANTHROPIC_API_KEY") do
      key when is_binary(key) and key != "" ->
        key

      _unset ->
        Mix.raise(
          "Set ANTHROPIC_API_KEY to your Anthropic key in this shell first: this task calls " <>
            "Anthropic for real"
        )
    end
  end

  defp received(options) do
    case options[:received] do
      nil -> Clock.date(DateTime.utc_now())
      day -> Date.from_iso8601!(day)
    end
  end

  defp print(reading) do
    reading.lines
    |> Enum.with_index(1)
    |> Enum.each(fn {line, index} ->
      Mix.shell().info("Line #{index}, #{line.family}")
      Enum.each(line.fields, &Mix.shell().info("  " <> field(&1)))
    end)

    Mix.shell().info("""
    Site       #{reading.site_hint || "-"}
    Window     #{reading.requested_from || "-"} to #{reading.requested_to || "-"}
    Needed by  #{reading.needed_by || "-"}
    Contact    #{Enum.join(Enum.reject([reading.contact_name, reading.contact_role], &is_nil/1), ", ")}
    """)
  end

  defp field(field) do
    value = String.pad_trailing(field.value || "-", 24)
    source = if field.source, do: inspect(field.source), else: ""
    "#{String.pad_trailing(field.attribute, 12)} #{value} #{field.confidence}%  #{source}"
  end

  # Where Claude's reading differs from the phrases': what changes a line's route or the form.
  defp compared(label, by_phrases, by_claude) do
    lines =
      if length(by_phrases.lines) == length(by_claude.lines),
        do: [],
        else: [
          "lines: #{length(by_phrases.lines)} by phrases, #{length(by_claude.lines)} by Claude"
        ]

    fields =
      for {phrases, claude} <- Enum.zip(by_phrases.lines, by_claude.lines),
          {a, b} <- Enum.zip(phrases.fields, claude.fields),
          a.value != b.value or unsure?(a) != unsure?(b),
          do: "#{a.attribute}: #{shown(a)} by phrases, #{shown(b)} by Claude"

    hints =
      for key <- [:site_hint, :requested_from, :requested_to, :needed_by, :contact_name],
          Map.get(by_phrases, key) != Map.get(by_claude, key),
          do:
            "#{key}: #{inspect(Map.get(by_phrases, key))} by phrases, " <>
              "#{inspect(Map.get(by_claude, key))} by Claude"

    case lines ++ fields ++ hints do
      [] -> "#{label}: the same"
      differences -> Enum.join(["#{label}:" | Enum.map(differences, &("  " <> &1))], "\n")
    end
  end

  defp unsure?(field), do: field.confidence < Catalog.current().min_confidence
  defp shown(field), do: "#{field.value || "empty"} (#{field.confidence}%)"

  defp usage(report) do
    "Read by #{report.model} in #{report.milliseconds} ms: #{total([report])}"
  end

  defp total(reports) do
    usage =
      Enum.reduce(reports, %{input: 0, cache_read: 0, cache_write: 0, output: 0}, fn report,
                                                                                     sum ->
        Map.merge(sum, report.usage, fn _kind, a, b -> a + b end)
      end)

    dollars = Enum.sum(for {kind, count} <- usage, do: count * @prices[kind] / 1_000_000)

    "#{usage.input} input tokens, #{usage.cache_read} read from the cache and " <>
      "#{usage.cache_write} written to it, #{usage.output} output tokens: " <>
      "$#{:erlang.float_to_binary(dollars, decimals: 4)} at Claude Opus 5.5's prices"
  end

  defp record(path, body) do
    File.write!(path, [Jason.encode_to_iodata!(body, pretty: true), "\n"])
    Mix.shell().info("Anthropic's answer is in #{path}")
  end

  defp task, do: Mix.Task.task_name(__MODULE__)
end
