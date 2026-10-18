defmodule CheckMyFeed do
  @moduledoc """
  Checks a podcast feed (raw XML string) against published standards and
  reports where it falls short.

  The library never fetches anything and never fixes up the feed before
  looking at it: what it sees is exactly what a podcast app would get.
  """

  alias CheckMyFeed.{Feed, Report, Rules}

  @standard_names %{
    rss2: "RSS 2.0",
    apple: "Apple Podcasts",
    podcasting20: "Podcasting 2.0"
  }

  @doc """
  Runs all rules against `xml`.

  Returns `{:ok, %CheckMyFeed.Report{}}` with the `findings` (problems), the
  `passed` rules and the `not_applicable` ones (nothing in the feed for them to
  check), or `{:error, {:invalid_xml, reason}}` if the document can't be parsed
  at all.
  """
  def check(xml) when is_binary(xml) do
    with {:ok, feed} <- Feed.parse(xml) do
      results = for rule <- Rules.all(), do: {rule, Rules.run(rule, feed)}

      {:ok,
       %Report{
         findings:
           for({_rule, details} when is_list(details) <- results, finding <- details, do: finding),
         passed: for({rule, []} <- results, do: rule),
         not_applicable: for({rule, :not_applicable} <- results, do: rule)
       }}
    end
  end

  @doc """
  The display name of a rule set, as found in `CheckMyFeed.Rule.standard` and
  `CheckMyFeed.Finding.standard`, e.g. `standard_name(:apple)` is "Apple Podcasts".
  """
  def standard_name(standard), do: Map.get(@standard_names, standard, to_string(standard))
end
