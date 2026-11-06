defmodule CheckMyFeed.Rules.Rss2 do
  @moduledoc "Rules from the RSS 2.0 specification."

  use Gettext, backend: CheckMyFeed.Gettext

  alias CheckMyFeed.{Feed, Rule}

  @spec_url "https://www.rssboard.org/rss-specification"

  def rules do
    [
      rule(
        "rss2.root",
        dgettext(
          "rules",
          "The document's root element must be <rss> with version=\"2.0\". " <>
            "Podcast apps use this to recognise the feed format."
        ),
        &root/1
      ),
      rule(
        "rss2.channel",
        dgettext(
          "rules",
          "The <rss> element must contain a <channel> holding the podcast's " <>
            "metadata and its episodes."
        ),
        &channel/1
      ),
      rule(
        "rss2.channel.required",
        dgettext(
          "rules",
          "A channel must have a <title>, a <link> and a <description>. " <>
            "They are what a directory shows for the podcast."
        ),
        &channel_required/1
      ),
      rule(
        "rss2.item.title_or_description",
        dgettext(
          "rules",
          "Every <item> needs at least a <title> or a <description>, " <>
            "otherwise the episode has nothing to display."
        ),
        &item_title_or_description/1
      ),
      rule(
        "rss2.enclosure",
        dgettext(
          "rules",
          "An <enclosure> needs url, length and type attributes. " <>
            "Without them apps can't download or play the episode."
        ),
        &enclosure/1
      )
    ]
  end

  defp rule(id, description, check) do
    %Rule{
      id: id,
      standard: :rss2,
      severity: :error,
      description: description,
      spec_url: @spec_url,
      check: check
    }
  end

  defp root(%Feed{root: root}) do
    cond do
      root.name != :rss ->
        [dgettext("rules", "Root element is <%{name}>, expected <rss>.", name: root.name)]

      Feed.attr(root, :version) == "2.0" ->
        []

      true ->
        [
          dgettext("rules", "<rss> has version=%{version}, expected \"2.0\".",
            version: inspect(Feed.attr(root, :version))
          )
        ]
    end
  end

  defp channel(%Feed{root: %{name: :rss}, channel: nil}),
    do: [dgettext("rules", "No <channel> inside <rss>.")]

  defp channel(%Feed{root: %{name: :rss}}), do: []
  # not an <rss> document at all, rss2.root reports that
  defp channel(_feed), do: :not_applicable

  defp channel_required(%Feed{channel: nil}), do: :not_applicable

  defp channel_required(%Feed{channel: channel}) do
    for name <- [:title, :link, :description],
        Feed.text(Feed.child(channel, name)) == nil,
        do: dgettext("rules", "Channel has no <%{name}> (or it is empty).", name: name)
  end

  defp item_title_or_description(%Feed{items: []}), do: :not_applicable

  defp item_title_or_description(%Feed{items: items}) do
    for {item, index} <- Enum.with_index(items, 1),
        Feed.text(Feed.child(item, :title)) == nil,
        Feed.text(Feed.child(item, :description)) == nil,
        do:
          dgettext("rules", "Item %{index} has neither <title> nor <description>.", index: index)
  end

  defp enclosure(%Feed{items: items}) do
    enclosures =
      for {item, index} <- Enum.with_index(items, 1),
          enclosure <- Feed.children(item, :enclosure),
          do: {enclosure, index}

    if enclosures == [] do
      :not_applicable
    else
      for {enclosure, index} <- enclosures,
          key <- [:url, :length, :type],
          blank?(Feed.attr(enclosure, key)),
          do:
            dgettext("rules", "Item %{index}: <enclosure> is missing the %{key} attribute.",
              index: index,
              key: key
            )
    end
  end

  defp blank?(value), do: value in [nil, ""]
end
