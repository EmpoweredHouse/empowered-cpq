defmodule KestrowSalesWeb.Icons do
  @moduledoc """
  The Sales design's own marks, drawn as it draws them: the doorset mark of the brand, and the
  few line icons its screens use. Heroicons has none of them in the design's strokes, so they
  are inline SVG.
  """
  use Phoenix.Component

  @doc "The doorset mark: an outline in the text's colour, its handle in `--accent-mark`."
  attr :size, :integer, default: 22

  def doorset(assigns) do
    ~H"""
    <svg
      width={@size}
      height={@size}
      viewBox="0 0 24 24"
      aria-hidden="true"
      fill="none"
      stroke="currentColor"
      stroke-width="1.5"
      stroke-linejoin="miter"
    >
      <path d="M4.5 21V3h15v18"></path>
      <path d="M2.5 21h19"></path>
      <path d="M8 21V6.5h8V21"></path>
      <rect
        x="13.1"
        y="12.5"
        width="1.9"
        height="1.9"
        stroke="none"
        style="fill: var(--accent-mark)"
      >
      </rect>
    </svg>
    """
  end

  @doc "A plus, for New inquiry."
  def plus(assigns) do
    ~H"""
    <svg
      width="14"
      height="14"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.8"
      aria-hidden="true"
    >
      <path d="M12 5v14M5 12h14"></path>
    </svg>
    """
  end

  @doc "An arrow to the right, for a button that moves on."
  def arrow(assigns) do
    ~H"""
    <svg
      width="15"
      height="15"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.6"
      aria-hidden="true"
    >
      <path d="M5 12h14M13 6l6 6-6 6"></path>
    </svg>
    """
  end

  @doc "The moon the light theme shows, to switch to dark."
  attr :class, :string, default: nil

  def moon(assigns) do
    ~H"""
    <svg
      class={@class}
      width="17"
      height="17"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.5"
      aria-hidden="true"
    >
      <path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"></path>
    </svg>
    """
  end

  @doc "The sun the dark theme shows, to switch to light."
  attr :class, :string, default: nil

  def sun(assigns) do
    ~H"""
    <svg
      class={@class}
      width="17"
      height="17"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.5"
      aria-hidden="true"
    >
      <circle cx="12" cy="12" r="4"></circle>
      <path d="M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M4.9 4.9l1.8 1.8M17.3 17.3l1.8 1.8M4.9 19.1l1.8-1.8M17.3 6.7l1.8-1.8">
      </path>
    </svg>
    """
  end

  @doc "Two arrows round, for Replay and Refresh."
  attr :direction, :atom, values: [:back, :forward], default: :back

  def again(assigns) do
    ~H"""
    <svg
      width="14"
      height="14"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.6"
      aria-hidden="true"
    >
      <%= if @direction == :back do %>
        <path d="M4 12a8 8 0 1 0 2.4-5.7"></path>
        <path d="M4 4v4.5h4.5"></path>
      <% else %>
        <path d="M20 12a8 8 0 1 1-2.4-5.7"></path>
        <path d="M20 4v4.5h-4.5"></path>
      <% end %>
    </svg>
    """
  end

  @doc "A small tick, for what passes."
  attr :size, :integer, default: 14
  attr :class, :string, default: nil
  attr :style, :string, default: "stroke: var(--accent-mark)"

  def tick(assigns) do
    ~H"""
    <svg
      class={@class}
      width={@size}
      height={@size}
      viewBox="0 0 16 16"
      fill="none"
      stroke-width="1.7"
      aria-hidden="true"
      style={@style}
    >
      <path d="M3.5 8.4l3 3 6-6.6"></path>
    </svg>
    """
  end

  @doc "The chevron of a select."
  def chevron(assigns) do
    ~H"""
    <svg
      width="14"
      height="14"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.6"
      aria-hidden="true"
    >
      <path d="M6 9l6 6 6-6"></path>
    </svg>
    """
  end

  @doc "Two sheets, for Copy questions."
  def copy(assigns) do
    ~H"""
    <svg
      width="14"
      height="14"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.6"
      aria-hidden="true"
    >
      <rect x="8" y="8" width="12" height="12" rx="1.5"></rect>
      <path d="M16 8V5.5A1.5 1.5 0 0 0 14.5 4h-9A1.5 1.5 0 0 0 4 5.5v9A1.5 1.5 0 0 0 5.5 16H8"></path>
    </svg>
    """
  end
end
