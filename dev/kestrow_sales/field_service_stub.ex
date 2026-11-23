defmodule KestrowSales.FieldServiceStub do
  @moduledoc """
  Field service as development has it, where nobody signs in through EHOS and so no credential
  for `kestrow-field-service` exists: plausible answers, the same for the same request, and no
  call. Compiled in development and tests alone (`elixirc_paths/1` in `mix.exs`), so no release
  holds it.

  An installation starts when the parts are in, counted in calendar days from today, or on the
  day asked for if that is later; a crew of two works eight hours a day; with fewer than three
  installers qualified for it, the crews limit the start, a week later.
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
  def order_status(_session, _order_id) do
    {:ok,
     %{
       stage: "received",
       confirmed_from: nil,
       confirmed_to: nil,
       kit_status: "not_started",
       crew_assigned: false,
       reached: %{"received_at" => DateTime.to_iso8601(Clock.current().now())}
     }}
  end

  defp installers(qualifications), do: if("electrician" in qualifications, do: 2, else: 4)

  defp start(parts_in, requested_from, installers) when installers < 3,
    do: {Date.add(later(parts_in, requested_from), 7), :crew}

  defp start(parts_in, requested_from, _installers) do
    if Date.compare(parts_in, requested_from) == :gt,
      do: {parts_in, :parts},
      else: {requested_from, :crew}
  end

  defp later(a, b), do: if(Date.compare(a, b) == :gt, do: a, else: b)
end
