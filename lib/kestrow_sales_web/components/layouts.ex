defmodule KestrowSalesWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use KestrowSalesWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="navbar px-4 sm:px-6 lg:px-8">
      <div class="flex-1">
        <a href="/" class="flex-1 flex w-fit items-center gap-2">
          <img src={~p"/images/logo.svg"} width="36" />
          <span class="text-sm font-semibold">v{Application.spec(:phoenix, :vsn)}</span>
        </a>
      </div>
      <div class="flex-none">
        <ul class="flex flex-column px-1 space-x-4 items-center">
          <li>
            <a href="https://phoenixframework.org/" class="btn btn-ghost">Website</a>
          </li>
          <li>
            <a href="https://github.com/phoenixframework/phoenix" class="btn btn-ghost">GitHub</a>
          </li>
          <li>
            <.theme_toggle />
          </li>
          <li>
            <a href="https://phoenix.hexdocs.pm/overview.html" class="btn btn-primary">
              Get Started <span aria-hidden="true">&rarr;</span>
            </a>
          </li>
        </ul>
      </div>
    </header>

    <main class="px-4 py-20 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-2xl space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  The frame of every page of Kestrow Sales, as the Sales design draws it: the top bar (the
  doorset mark, Pipeline and Dashboard, the "Demo data" badge, the day and time, New inquiry for
  an estimator, the person signed in and the theme switch), then the page.

  The way out is in the person's menu here, since the design's top bar replaces the root layout's
  bar on these pages (`KestrowSalesWeb.SignInComponents`).
  """
  attr :flash, :map, required: true
  attr :person, :map, required: true, doc: "`KestrowSalesWeb.Person`"
  attr :now, DateTime, required: true
  attr :nav, :atom, values: [:pipeline, :dashboard], default: :pipeline
  attr :new_inquiry, :boolean, default: true, doc: "offer New inquiry to an estimator"
  slot :inner_block, required: true

  def shell(assigns) do
    ~H"""
    <div class="k-app k-ambient" id="k-app">
      <header class="k-top">
        <.link class="k-brand" navigate={~p"/"} aria-label="Kestrow Sales, pipeline">
          <KestrowSalesWeb.Icons.doorset />
          <span>Kestrow &amp; Sons</span>
          <span class="k-brand-sep"></span>
          <span class="eh-eyebrow">Sales</span>
        </.link>
        <nav class="k-nav" aria-label="Main">
          <.link
            id="nav-pipeline"
            navigate={~p"/"}
            aria-current={if @nav == :pipeline, do: "page"}
          >
            Pipeline
          </.link>
          <.link
            id="nav-dashboard"
            navigate={~p"/dashboard"}
            aria-current={if @nav == :dashboard, do: "page"}
          >
            Dashboard
          </.link>
        </nav>
        <div style="flex: 1"></div>
        <span class="badge">Demo data</span>
        <span class="eh-record" id="clock">
          {KestrowSalesWeb.Format.day(@now)} · {KestrowSalesWeb.Format.time(@now)}
        </span>
        <.link
          :if={@new_inquiry and @person.estimator?}
          id="new-inquiry"
          class="btn btn-accent btn-sm"
          navigate={~p"/inquiries/new"}
        >
          <KestrowSalesWeb.Icons.plus />New inquiry
        </.link>
        <details class="k-person-menu" id="person-menu">
          <summary class="k-person" aria-label={"#{@person.name}, #{@person.role}"}>
            <span class="k-avatar" aria-hidden="true">{@person.initials}</span>
            <span class="k-person-name"><b>{@person.name}</b><span>{@person.role}</span></span>
          </summary>
          <div class="k-person-pop">
            <.form for={%{}} id="sign-out" action="/auth/ehos/sign-out" method="post">
              <button type="submit" class="btn btn-ghost btn-sm">Sign out</button>
            </.form>
          </div>
        </details>
        <button
          id="theme-toggle"
          class="k-icon-btn"
          type="button"
          phx-click={JS.dispatch("phx:toggle-theme")}
        >
          <KestrowSalesWeb.Icons.moon class="k-theme-moon" />
          <KestrowSalesWeb.Icons.sun class="k-theme-sun" />
          <span class="sr-only k-theme-moon">Switch to the dark theme</span>
          <span class="sr-only k-theme-sun">Switch to the light theme</span>
        </button>
      </header>
      <.flash_group flash={@flash} />
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
