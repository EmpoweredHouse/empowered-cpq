defmodule KestrowSalesWeb.Person do
  @moduledoc """
  The person signed in, as the top bar shows them: their name, as EHOS keeps it by their
  credential's id (`EhosContract.Auth.People`, one person asked for, docs/people.md), and what
  they are here, from the roles
  their credential's capabilities come from. An estimator receives inquiries; an engineer
  approves lines. A person EHOS names nobody for is shown by their role alone.
  """

  alias EhosContract.Actor
  alias EhosContract.Auth.People
  alias KestrowSalesWeb.Format

  @enforce_keys [:subject, :name, :initials, :role, :estimator?, :engineer?]
  defstruct @enforce_keys

  @typedoc "The person signed in."
  @type t :: %__MODULE__{
          subject: String.t(),
          name: String.t(),
          initials: String.t(),
          role: String.t(),
          estimator?: boolean(),
          engineer?: boolean()
        }

  @doc "The person `actor` is."
  @spec of(Actor.t()) :: t()
  def of(%Actor{subject: subject, capabilities: capabilities}) do
    estimator? = MapSet.member?(capabilities, "kestrow-sales.receive_inquiry")
    engineer? = MapSet.member?(capabilities, "kestrow-sales.approve_line")
    role = role(estimator?, engineer?)
    name = name(subject) || role

    %__MODULE__{
      subject: subject,
      name: name,
      initials: Format.initials(name),
      role: if(name == role, do: "", else: role),
      estimator?: estimator?,
      engineer?: engineer?
    }
  end

  defp name(subject) do
    case People.directory().get(subject) do
      {:ok, %{name: name}} when is_binary(name) and name != "" -> name
      _no_name -> nil
    end
  end

  defp role(true, true), do: "Estimator, engineer"
  defp role(true, false), do: "Estimator"
  defp role(false, true), do: "Engineer"
  defp role(false, false), do: "Signed in"
end
