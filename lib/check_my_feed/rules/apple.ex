defmodule CheckMyFeed.Rules.Apple do
  @moduledoc """
  Rules from the Apple Podcasts RSS requirements. Only what can be checked from
  the feed text alone: no artwork is downloaded, so pixel sizes aren't verified.

  Assumes the conventional `itunes:` namespace prefix.
  """

  alias CheckMyFeed.{Feed, Rule}
  alias CheckMyFeed.Rules.AppleCategories

  @requirements "https://podcasters.apple.com/support/823-podcast-requirements"
  @artwork "https://podcasters.apple.com/support/artwork-requirements"
  @categories "https://podcasters.apple.com/support/1691-apple-podcasts-categories"
  @tags "https://help.apple.com/itc/podcasts_connect/#/itcb54353390"

  @image_extensions [".jpg", ".jpeg", ".png"]
  @episode_types ["full", "trailer", "bonus"]
  @media_types ~w(audio/mpeg audio/mp3 audio/x-m4a audio/mp4 audio/aac video/quicktime
                  video/mp4 video/x-m4v application/pdf application/epub+zip document/x-epub)

  def rules do
    [
      rule(
        "apple.channel.image",
        :error,
        @artwork,
        "The channel needs artwork: an <itunes:image> element with an href. " <>
          "Apple Podcasts won't list a show without a cover.",
        &channel_image/1
      ),
      rule(
        "apple.channel.image.format",
        :warning,
        @artwork,
        "Artwork must be a JPEG or PNG image, and the file extension must match. " <>
          "(Pixel size isn't checked here.)",
        &channel_image_format/1
      ),
      rule(
        "apple.channel.language",
        :warning,
        @tags,
        "The channel should declare its <language>, so apps can group and filter shows by language.",
        &channel_language/1
      ),
      rule(
        "apple.channel.category",
        :warning,
        @categories,
        "A show should have at least one and at most two <itunes:category> elements.",
        &channel_category_count/1
      ),
      rule(
        "apple.channel.category.taxonomy",
        :warning,
        @categories,
        "Categories and subcategories must come from Apple's list, and a subcategory " <>
          "must be nested inside its own parent category.",
        &channel_category_taxonomy/1
      ),
      rule(
        "apple.channel.explicit",
        :warning,
        @tags,
        "The channel should have <itunes:explicit> set to true or false (the older yes/no values are deprecated).",
        &channel_explicit/1
      ),
      rule(
        "apple.channel.episodes",
        :error,
        @requirements,
        "A feed needs at least one episode.",
        &channel_episodes/1
      ),
      rule(
        "apple.item.guid",
        :error,
        @requirements,
        "Every episode needs a <guid> that never changes. Apple uses it to tell " <>
          "episodes apart, so a changing guid re-publishes the episode as a new one.",
        &item_guid/1
      ),
      rule(
        "apple.item.guid.unique",
        :error,
        @requirements,
        "Each episode's <guid> must be unique within the feed, otherwise episodes get merged or dropped.",
        &item_guid_unique/1
      ),
      rule(
        "apple.item.enclosure",
        :error,
        @requirements,
        "Every episode needs exactly one <enclosure> pointing to its media file.",
        &item_enclosure/1
      ),
      rule(
        "apple.enclosure.length",
        :error,
        @requirements,
        "The enclosure length is the file size in bytes and must be a whole number.",
        &enclosure_length/1
      ),
      rule(
        "apple.enclosure.url",
        :warning,
        @requirements,
        "The enclosure url must be an http(s) URL without non-ASCII characters.",
        &enclosure_url/1
      ),
      rule(
        "apple.enclosure.type.format",
        :error,
        @requirements,
        "The enclosure type must be a MIME type such as audio/mpeg.",
        &enclosure_type_format/1
      ),
      rule(
        "apple.enclosure.type.supported",
        :warning,
        @requirements,
        "Apple Podcasts plays MP3, M4A, MP4, M4V and MOV media (plus PDF and EPUB); " <>
          "other enclosure types are ignored.",
        &enclosure_type_supported/1
      ),
      rule(
        "apple.item.episode_type",
        :warning,
        @tags,
        "<itunes:episodeType> must be full, trailer or bonus.",
        &item_episode_type/1
      ),
      rule(
        "apple.item.numbering",
        :warning,
        @tags,
        "<itunes:episode> and <itunes:season> must be positive whole numbers.",
        &item_numbering/1
      ),
      rule(
        "apple.item.numbering.duplicates",
        :warning,
        @tags,
        "Two full episodes shouldn't share the same season and episode number.",
        &item_numbering_duplicates/1
      ),
      rule(
        "apple.item.numbering.consistency",
        :info,
        @tags,
        "If some full episodes carry an <itunes:episode> number, the others should too, " <>
          "otherwise apps can't order them reliably.",
        &item_numbering_consistency/1
      )
    ]
  end

  defp rule(id, severity, spec_url, description, check) do
    %Rule{
      id: id,
      standard: :apple,
      severity: severity,
      description: description,
      spec_url: spec_url,
      check: check
    }
  end

  # Without a channel there is nothing to check; rss2.channel reports that.
  defp with_channel(%Feed{channel: nil}, _fun), do: []
  defp with_channel(%Feed{channel: channel}, fun), do: fun.(channel)

  defp numbered_items(%Feed{items: items}), do: Enum.with_index(items, 1)

  ## Channel

  defp channel_image(feed) do
    with_channel(feed, fn channel ->
      image = Feed.child(channel, :"itunes:image")

      if blank?(Feed.attr(image, :href)),
        do: ["Channel has no <itunes:image> with an href."],
        else: []
    end)
  end

  defp channel_image_format(feed) do
    with_channel(feed, fn channel ->
      href = Feed.attr(Feed.child(channel, :"itunes:image"), :href)

      with false <- blank?(href),
           extension when extension != "" <- href |> URI.parse() |> Map.get(:path) |> ext(),
           false <- extension in @image_extensions do
        ["Artwork #{href} has the extension #{extension}, expected .jpg, .jpeg or .png."]
      else
        _ -> []
      end
    end)
  end

  defp ext(nil), do: ""
  defp ext(path), do: path |> Path.extname() |> String.downcase()

  defp channel_language(feed) do
    with_channel(feed, fn channel ->
      if Feed.text(Feed.child(channel, :language)) == nil,
        do: ["Channel has no <language>."],
        else: []
    end)
  end

  defp channel_category_count(feed) do
    with_channel(feed, fn channel ->
      case length(Feed.children(channel, :"itunes:category")) do
        0 -> ["Channel has no <itunes:category>."]
        n when n > 2 -> ["Channel has #{n} categories, Apple takes at most two."]
        _ -> []
      end
    end)
  end

  defp channel_category_taxonomy(feed) do
    with_channel(feed, fn channel ->
      taxonomy = AppleCategories.all()

      for category <- Feed.children(channel, :"itunes:category"),
          name = Feed.attr(category, :text),
          detail <- category_problems(taxonomy, name, category),
          do: detail
    end)
  end

  defp category_problems(taxonomy, name, category) do
    case Map.fetch(taxonomy, name) do
      :error ->
        ["#{inspect(name)} is not an Apple Podcasts category."]

      {:ok, subcategories} ->
        for sub <- Feed.children(category, :"itunes:category"),
            sub_name = Feed.attr(sub, :text),
            sub_name not in subcategories,
            do: "#{inspect(sub_name)} is not a subcategory of #{inspect(name)}."
    end
  end

  defp channel_explicit(feed) do
    with_channel(feed, fn channel ->
      case Feed.text(Feed.child(channel, :"itunes:explicit")) do
        nil ->
          ["Channel has no <itunes:explicit>."]

        value ->
          if String.downcase(value) in ["true", "false"],
            do: [],
            else: ["<itunes:explicit> is #{inspect(value)}, expected \"true\" or \"false\"."]
      end
    end)
  end

  defp channel_episodes(feed) do
    with_channel(feed, fn _channel ->
      if feed.items == [], do: ["The feed has no episodes."], else: []
    end)
  end

  ## Items

  defp item_guid(feed) do
    for {item, index} <- numbered_items(feed),
        Feed.text(Feed.child(item, :guid)) == nil,
        do: "Item #{index} has no <guid>."
  end

  defp item_guid_unique(feed) do
    feed
    |> numbered_items()
    |> Enum.flat_map(fn {item, index} ->
      case Feed.text(Feed.child(item, :guid)) do
        nil -> []
        guid -> [{guid, index}]
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {_guid, indexes} -> length(indexes) > 1 end)
    |> Enum.map(fn {guid, indexes} ->
      "The guid #{inspect(guid)} is used by items #{Enum.join(indexes, ", ")}."
    end)
  end

  defp item_enclosure(feed) do
    for {item, index} <- numbered_items(feed),
        detail <- enclosure_count_problem(index, length(Feed.children(item, :enclosure))),
        do: detail
  end

  defp enclosure_count_problem(_index, 1), do: []
  defp enclosure_count_problem(index, 0), do: ["Item #{index} has no <enclosure>."]

  defp enclosure_count_problem(index, n),
    do: ["Item #{index} has #{n} enclosures, Apple needs exactly one."]

  defp enclosures(feed) do
    for {item, index} <- numbered_items(feed),
        enclosure <- Feed.children(item, :enclosure),
        do: {enclosure, index}
  end

  defp enclosure_length(feed) do
    for {enclosure, index} <- enclosures(feed),
        length = Feed.attr(enclosure, :length),
        not blank?(length),
        not (length =~ ~r/^\d+$/),
        do: "Item #{index}: enclosure length #{inspect(length)} is not a whole number."
  end

  defp enclosure_url(feed) do
    for {enclosure, index} <- enclosures(feed),
        url = Feed.attr(enclosure, :url),
        not blank?(url),
        detail <- url_problems(url, index),
        do: detail
  end

  defp url_problems(url, index) do
    scheme = url |> URI.parse() |> Map.get(:scheme)

    [
      if(scheme in ["http", "https"],
        do: nil,
        else: "Item #{index}: enclosure url #{inspect(url)} is not an http(s) URL."
      ),
      if(url =~ ~r/[^\x00-\x7F]/,
        do: "Item #{index}: enclosure url contains non-ASCII characters.",
        else: nil
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp enclosure_type_format(feed) do
    for {enclosure, index} <- enclosures(feed),
        type = Feed.attr(enclosure, :type),
        not blank?(type),
        not (type =~ ~r/^[a-z0-9][a-z0-9!#$&^_.+-]*\/[a-z0-9][a-z0-9!#$&^_.+-]*$/i),
        do: "Item #{index}: enclosure type #{inspect(type)} is not a MIME type."
  end

  defp enclosure_type_supported(feed) do
    for {enclosure, index} <- enclosures(feed),
        type = Feed.attr(enclosure, :type),
        not blank?(type),
        String.downcase(type) not in @media_types,
        type =~ ~r/\//,
        do: "Item #{index}: enclosure type #{inspect(type)} is not one Apple Podcasts plays."
  end

  defp item_episode_type(feed) do
    for {item, index} <- numbered_items(feed),
        type = Feed.text(Feed.child(item, :"itunes:episodeType")),
        type not in @episode_types,
        do:
          "Item #{index}: <itunes:episodeType> is #{inspect(type)}, expected full, trailer or bonus."
  end

  defp item_numbering(feed) do
    for {item, index} <- numbered_items(feed),
        tag <- [:"itunes:episode", :"itunes:season"],
        value = Feed.text(Feed.child(item, tag)),
        not (value =~ ~r/^[1-9]\d*$/),
        do: "Item #{index}: <#{tag}> is #{inspect(value)}, expected a positive whole number."
  end

  # Trailers and bonus episodes are allowed to reuse or skip numbers.
  defp full_episodes(feed) do
    for {item, index} <- numbered_items(feed),
        Feed.text(Feed.child(item, :"itunes:episodeType")) in [nil, "full"],
        do: {item, index}
  end

  defp item_numbering_duplicates(feed) do
    feed
    |> full_episodes()
    |> Enum.flat_map(fn {item, index} ->
      case Feed.text(Feed.child(item, :"itunes:episode")) do
        nil -> []
        episode -> [{{Feed.text(Feed.child(item, :"itunes:season")), episode}, index}]
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {_key, indexes} -> length(indexes) > 1 end)
    |> Enum.map(fn {{season, episode}, indexes} ->
      where = if season, do: "season #{season}, episode #{episode}", else: "episode #{episode}"
      "Items #{Enum.join(indexes, ", ")} all claim #{where}."
    end)
  end

  defp item_numbering_consistency(feed) do
    {numbered, unnumbered} =
      feed
      |> full_episodes()
      |> Enum.split_with(fn {item, _index} ->
        Feed.text(Feed.child(item, :"itunes:episode")) != nil
      end)

    if numbered != [] and unnumbered != [] do
      indexes = unnumbered |> Enum.map(&elem(&1, 1)) |> Enum.take(5) |> Enum.join(", ")
      more = if length(unnumbered) > 5, do: " and #{length(unnumbered) - 5} more", else: ""

      [
        "#{length(numbered)} full episodes have <itunes:episode>, #{length(unnumbered)} " <>
          "don't (items #{indexes}#{more})."
      ]
    else
      []
    end
  end

  defp blank?(value), do: value in [nil, ""]
end
