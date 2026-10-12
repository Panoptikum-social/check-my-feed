defmodule CheckMyFeed.Rule do
  @moduledoc """
  A rule is plain data plus a check function.

  `check` receives the parsed `CheckMyFeed.Feed` and returns a list of detail
  strings, one per problem found. An empty list means the rule is satisfied;
  `:not_applicable` means the feed has nothing for the rule to check (an
  optional tag that isn't there, enclosure rules without enclosures, ...).
  """

  @enforce_keys [:id, :standard, :severity, :description, :spec_url, :check]
  defstruct [:id, :standard, :severity, :description, :spec_url, :check]

  @type t :: %__MODULE__{
          id: String.t(),
          standard: atom(),
          severity: CheckMyFeed.Finding.severity(),
          description: String.t(),
          spec_url: String.t(),
          check: (CheckMyFeed.Feed.t() -> [String.t()] | :not_applicable)
        }
end
