defmodule CheckMyFeed do
  @moduledoc """
  Checks a podcast feed (raw XML string) against published standards and
  reports where it falls short.

  The library never fetches anything and never fixes up the feed before
  looking at it: what it sees is exactly what a podcast app would get.
  """

  alias CheckMyFeed.{Feed, Rules}

  @doc """
  Runs all rules against `xml`.

  Returns `{:ok, findings}` (an empty list means nothing to complain about),
  or `{:error, {:invalid_xml, reason}}` if the document can't be parsed at all.
  """
  def check(xml) when is_binary(xml) do
    with {:ok, feed} <- Feed.parse(xml) do
      findings = Enum.flat_map(Rules.all(), &Rules.run(&1, feed))
      {:ok, findings}
    end
  end
end
