defmodule CheckMyFeed.Finding do
  @moduledoc """
  One problem found in a feed. `description` explains what the rule requires
  and why; `detail` says what exactly is wrong in this feed.
  """

  @enforce_keys [:rule_id, :standard, :severity, :description, :spec_url, :detail]
  defstruct [:rule_id, :standard, :severity, :description, :spec_url, :detail]

  @type severity :: :error | :warning | :info

  @type t :: %__MODULE__{
          rule_id: String.t(),
          standard: atom(),
          severity: severity(),
          description: String.t(),
          spec_url: String.t(),
          detail: String.t()
        }
end
