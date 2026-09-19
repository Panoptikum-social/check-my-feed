defmodule CheckMyFeed.Report do
  @moduledoc """
  The result of checking a feed: the problems found, and the rules that
  were checked and passed.
  """

  defstruct findings: [], passed: []

  @type t :: %__MODULE__{
          findings: [CheckMyFeed.Finding.t()],
          passed: [CheckMyFeed.Rule.t()]
        }
end
