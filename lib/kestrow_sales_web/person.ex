defmodule KestrowSalesWeb.Person do
  @moduledoc """
  The person signed in, as the top bar shows them: their name, from EHOS's people when EHOS
  knows them, else their subject; and what they are here, from the roles their credential's
  capabilities come from. An estimator receives inquiries; an engineer approves lines.
  """

  alias EhOsContract.Actor
  alias EhOsContract.Auth.People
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
    name = name(subject)

    %__MODULE__{
      subject: subject,
      name: name,
      initials: Format.initials(name),
      role: role(estimator?, engineer?),
      estimator?: estimator?,
      engineer?: engineer?
    }
  end

  defp name(subject) do
    case People.get(subject) do
      {:ok, %{name: name}} when is_binary(name) and name != "" -> name
      _unknown -> subject
    end
  end

  defp role(true, true), do: "Estimator, engineer"
  defp role(true, false), do: "Estimator"
  defp role(false, true), do: "Engineer"
  defp role(false, false), do: "Signed in"
end
