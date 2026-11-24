defmodule KestrowSales.FieldServiceStub do
  @moduledoc """
  Field service as development has it, where nobody signs in through EHOS and so no credential
  for `kestrow-field-service` exists: plausible answers, the same for the same request, and no
  call. Compiled in development and tests alone (`elixirc_paths/1` in `mix.exs`), so no release
  holds it.

  An order's number is made from its id, the same each time it is asked. An installation starts
  when the parts are in, counted in calendar days from today, or on the day asked for if that is
  later, limited by the `parts` (the dates, as field service says it); a crew of two works eight
  hours a day; with fewer than three installers qualified for it, the `crew` limits the start, a
  week later.
  """

  @behaviour KestrowSales.FieldService

  alias KestrowSales.Clock

  @impl true
  def estimate_installation_window(_session, request) do
    parts_in = Date.add(Clock.current().today(), request.parts_lead_days)
    installers = installers(request.required_qualifications)
    {start, limited_by} = start(parts_in, request.requested_from, installers)
    days = max(div(request.install_hours + 15, 16), 1)

    {:ok,
     %{
       earliest_start: start,
       estimated_end: Date.add(start, days - 1),
       limited_by: limited_by,
       qualified_installers: installers
     }}
  end

  @impl true
  def accept_order(_session, _order), do: :ok

  @impl true
  def order_status(_session, order_id) do
    {:ok,
     %{
       order_reference:
         "KO-" <> String.pad_leading(Integer.to_string(:erlang.phash2(order_id, 10_000)), 4, "0"),
       stage: "received",
       status: "received",
       confirmed_from: nil,
       confirmed_to: nil,
       confirmed_by: nil,
       proposed_from: nil,
       proposed_to: nil,
       kit_status: nil,
       kit_ready_by: nil,
       crew_assigned: false,
       crew: [],
       reached: %{"received_at" => DateTime.to_iso8601(Clock.current().now())}
     }}
  end

  defp installers(qualifications), do: if("electrician" in qualifications, do: 2, else: 4)

  defp start(parts_in, requested_from, installers) when installers < 3,
    do: {Date.add(later(parts_in, requested_from), 7), :crew}

  defp start(parts_in, requested_from, _installers),
    do: {later(parts_in, requested_from), :parts}

  defp later(a, b), do: if(Date.compare(a, b) == :gt, do: a, else: b)
end
