defmodule CheckMyFeed.Report do
  @moduledoc """
  The result of checking a feed: the problems found, the rules that were
  checked and passed, and the rules that had nothing to check (e.g. the
  enclosure rules on a feed without episodes).
  """

  defstruct findings: [], passed: [], not_applicable: []

  @type t :: %__MODULE__{
          findings: [CheckMyFeed.Finding.t()],
          passed: [CheckMyFeed.Rule.t()],
          not_applicable: [CheckMyFeed.Rule.t()]
        }
end
