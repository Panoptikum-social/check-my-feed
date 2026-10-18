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
      {:ok, report(results)}
    end
  end

  defp report(results) do
    %Report{
      findings:
        for({_rule, details} when is_list(details) <- results, finding <- details, do: finding),
      passed: for({rule, []} <- results, do: rule),
      not_applicable: for({rule, :not_applicable} <- results, do: rule)
    }
  end

  @doc """
  Judges measurements the caller took of what a feed points to (the library
  itself still downloads nothing) and returns a `CheckMyFeed.Report` like
  `check/1`, to be shown alongside it.

  `probes` is a map with any of:

    * `:artwork` - `[%{label: "Artwork", url: url, result: result}]` where
      result is `{:ok, %{format: "JPEG", width: 1400, height: 1400,
      colorspace: "sRGB", alpha: false, dpi: 72.0}}` (colorspace and dpi
      may be `nil` if unknown) or `{:error, reason}` if it couldn't be
      downloaded or read.
    * `:enclosures` - `[%{label: "Item 1", url: url, feed_length: "123",
      feed_type: "audio/mpeg", result: result}]` where result is
      `{:ok, %{status: 200, length: 123, type: "audio/mpeg"}}` (length and
      type `nil` if the server doesn't say) or `{:error, reason}`.
    * `:audio` - `[%{label: "Item 1", url: url, result: result}]` where result
      is `{:ok, %{codec: "mp3", container: "mp3", sample_rate: 44100,
      channels: 2, bit_rate: 128000, loudness: -16.2, true_peak: -1.4,
      seconds: 62.0}}` (from the first part of the file; any value may be
      `nil`), `{:error, :index_at_end}` for an MP4 file that can't be read
      from its start, or `{:error, reason}`.

  Only the rules for the keys present in `probes` run.
  """
  def check_probes(probes) when is_map(probes) do
    results = for rule <- Rules.Probes.rules_for(probes), do: {rule, Rules.run(rule, probes)}
    {:ok, report(results)}
  end

  @doc """
  The display name of a rule set, as found in `CheckMyFeed.Rule.standard` and
  `CheckMyFeed.Finding.standard`, e.g. `standard_name(:apple)` is "Apple Podcasts".
  """
  def standard_name(standard), do: Map.get(@standard_names, standard, to_string(standard))
end
