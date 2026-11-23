defmodule KestrowSalesWeb.Refusal do
  @moduledoc """
  A refused command, said to the person in a sentence under the button that sent it: the
  contract's rule when the engine names one, else what kind of refusal it was.
  """

  alias EhOsContract.Rejection

  @rules %{
    received_once: "An inquiry is received once.",
    line_on_the_quote: "That line is not one of the quote's.",
    asked_while_a_line_waits: "The customer is asked only while a line waits for an estimator.",
    asks_something: "Choose at least one question to ask.",
    reviewed_when_referred: "This line is no longer waiting for an engineer.",
    open_until_sent: "The quote is sent: its lines and site no longer change.",
    corrects_known_fields: "Change at least one field of the line.",
    requested_in_order: "The installation must end on or after the day it starts.",
    estimated_when_priced_for_a_site:
      "An estimate is recorded only for a priced quote whose site is confirmed.",
    sent_when_ready:
      "A quote is sent once priced, with its site confirmed and an installation estimate.",
    answered_once_sent: "The quote is answered once, after it is sent.",
    handed_over_as_accepted: "Only an accepted quote is handed over, once."
  }

  @doc "What to tell the person about `reason`."
  @spec message(term()) :: String.t()
  def message(%Rejection{invariant: rule}), do: Map.get(@rules, rule, "Refused: #{rule}.")
  def message(rule) when is_map_key(@rules, rule), do: Map.fetch!(@rules, rule)
  def message(:missing_capability), do: "Your sign-in does not allow this."
  def message(:signed_out), do: "Your sign-in ended. Sign in again."
  def message(:not_found), do: "That quote could not be found."
  def message(:not_priced), do: "The quote is not priced yet."
  def message(:already_read), do: "The inquiry was read meanwhile. Open it again to see the line."
  def message(:site_not_confirmed), do: "Confirm the site and dates first."
  def message({:invalid, _fields}), do: "Something in the form is missing or wrong."
  def message(%{errors: _errors}), do: "Something in the form is missing or wrong."
  def message(_reason), do: "That could not be done. Try again."
end
