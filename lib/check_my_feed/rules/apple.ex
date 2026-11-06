defmodule CheckMyFeed.Rules.Apple do
  @moduledoc """
  Rules from the Apple Podcasts RSS requirements ("A Podcaster's Guide to RSS").
  Only what can be checked from the feed text alone: no artwork is downloaded,
  so pixel size, colorspace, alpha channel and dpi aren't verified.

  Assumes the conventional `itunes:` namespace prefix.
  """

  use Gettext, backend: CheckMyFeed.Gettext

  alias CheckMyFeed.{Feed, Rule}
  alias CheckMyFeed.Rules.AppleCategories

  @requirements "https://podcasters.apple.com/support/823-podcast-requirements"
  @artwork "https://podcasters.apple.com/artwork-guide"
  @categories "https://podcasters.apple.com/support/1691-apple-podcasts-categories"
  @tags "https://help.apple.com/itc/podcasts_connect/#/itcb54353390"

  @itunes_namespace "http://www.itunes.com/dtds/podcast-1.0.dtd"
  @image_extensions [".jpg", ".jpeg", ".png"]
  @episode_types ["full", "trailer", "bonus"]
  @show_types ["episodic", "serial"]
  @media_types ~w(audio/x-m4a audio/mpeg video/quicktime video/mp4 video/x-m4v application/pdf)
  @media_extensions ~w(.m4a .mp3 .mov .mp4 .m4v .pdf)
  # Not in Apple's list of supported types, but its audio page accepts AAC in ADTS
  # ("we recommend the MP4 format over ADTS"), so it is tolerated with a hint.
  @adts_type "audio/aac"
  @adts_extension ".aac"
  @transcript_types ~w(text/vtt application/srt application/x-subrip)
  @short_text_tags [
    :title,
    :"itunes:title",
    :"itunes:author",
    :link,
    :copyright,
    :generator,
    :guid
  ]
  @channel_description_bytes 4000
  @item_description_characters 10_000
  @short_text_characters 255
  @rfc2822_date ~r/^(?:[A-Za-z]{3},\s*)?\d{1,2}\s+[A-Za-z]{3}\s+\d{2,4}\s+\d{2}:\d{2}(?::\d{2})?\s+(?:[+-]\d{4}|[A-Za-z]{1,5})$/

  def rules do
    [
      rule(
        "apple.namespace",
        :error,
        @tags,
        dgettext(
          "rules",
          "The <rss> element must declare xmlns:itunes=\"%{namespace}\" exactly " <>
            "(case sensitive). Without it Apple Podcasts ignores every itunes: tag.",
          namespace: @itunes_namespace
        ),
        &namespace/1
      ),
      rule(
        "apple.channel.image",
        :error,
        @artwork,
        dgettext(
          "rules",
          "The channel needs artwork: an <itunes:image> element with an href. " <>
            "Apple Podcasts won't list a show without a cover."
        ),
        &channel_image/1
      ),
      rule(
        "apple.channel.image.format",
        :warning,
        @artwork,
        dgettext(
          "rules",
          "Show and episode artwork must be a PNG or JPG image, and the file extension " <>
            "must match. Apple also wants it square, 1400 to 3000 pixels per side, without " <>
            "an alpha channel. (Only the extension is checked here, the image isn't downloaded.)"
        ),
        &image_format/1
      ),
      rule(
        "apple.channel.language",
        :error,
        @tags,
        dgettext(
          "rules",
          "The channel must declare its <language> as an ISO 639 code. Apple Podcasts " <>
            "fails validation for a missing or invalid language."
        ),
        &channel_language/1
      ),
      rule(
        "apple.channel.category",
        :error,
        @categories,
        dgettext("rules", "A show needs at least one <itunes:category> element."),
        &channel_category_missing/1
      ),
      rule(
        "apple.channel.category.count",
        :info,
        @categories,
        dgettext(
          "rules",
          "Apple Podcasts lists a show in at most two categories and only reads the first " <>
            "category and subcategory from the feed; any further ones are ignored."
        ),
        &channel_category_count/1
      ),
      rule(
        "apple.channel.category.taxonomy",
        :warning,
        @categories,
        dgettext(
          "rules",
          "Categories and subcategories must come from Apple's list, and a subcategory " <>
            "must be nested inside its own parent category."
        ),
        &channel_category_taxonomy/1
      ),
      rule(
        "apple.channel.explicit",
        :error,
        @tags,
        dgettext(
          "rules",
          "The channel must have <itunes:explicit> set to true or false " <>
            "(the older yes/no values are deprecated)."
        ),
        &channel_explicit/1
      ),
      rule(
        "apple.channel.type",
        :warning,
        @tags,
        dgettext("rules", "<itunes:type> must be episodic or serial."),
        &channel_type/1
      ),
      rule(
        "apple.description.length",
        :warning,
        @tags,
        dgettext(
          "rules",
          "A show description may be up to %{bytes} bytes, " <>
            "an episode description up to %{characters} characters.",
          bytes: @channel_description_bytes,
          characters: @item_description_characters
        ),
        &description_length/1
      ),
      rule(
        "apple.short_text.length",
        :warning,
        @tags,
        dgettext(
          "rules",
          "Tag values such as <title>, <itunes:author> or <link> are limited to " <>
            "%{characters} characters.",
          characters: @short_text_characters
        ),
        &short_text_length/1
      ),
      rule(
        "apple.block_complete",
        :info,
        @tags,
        dgettext(
          "rules",
          "<itunes:block> and <itunes:complete> only take effect with the value Yes."
        ),
        &block_complete/1
      ),
      rule(
        "apple.channel.episodes",
        :error,
        @requirements,
        dgettext("rules", "A feed needs at least one episode."),
        &channel_episodes/1
      ),
      rule(
        "apple.item.title",
        :error,
        @tags,
        dgettext(
          "rules",
          "Every episode needs a <title>, without the episode or season number and " <>
            "without repeating the show title."
        ),
        &item_title/1
      ),
      rule(
        "apple.item.pubdate",
        :info,
        @tags,
        dgettext(
          "rules",
          "Episodes should have a <pubDate> in RFC 2822 format, e.g. Sat, 01 Apr 2023 19:00:00 GMT."
        ),
        &item_pubdate/1
      ),
      rule(
        "apple.item.explicit",
        :warning,
        @tags,
        dgettext("rules", "An episode's <itunes:explicit> must be true or false."),
        &item_explicit/1
      ),
      rule(
        "apple.item.guid",
        :error,
        @requirements,
        dgettext(
          "rules",
          "Every episode needs a <guid> that never changes. Apple uses it to tell " <>
            "episodes apart, so a changing guid re-publishes the episode as a new one. " <>
            "(Without a guid Apple falls back to the enclosure URL, which then must never change.)"
        ),
        &item_guid/1
      ),
      rule(
        "apple.item.guid.unique",
        :error,
        @requirements,
        dgettext(
          "rules",
          "Each episode's <guid> must be unique within the feed, otherwise episodes get merged or dropped."
        ),
        &item_guid_unique/1
      ),
      rule(
        "apple.item.enclosure",
        :error,
        @requirements,
        dgettext(
          "rules",
          "Every episode needs exactly one <enclosure> pointing to its media file."
        ),
        &item_enclosure/1
      ),
      rule(
        "apple.enclosure.length",
        :error,
        @requirements,
        dgettext(
          "rules",
          "The enclosure length is the file size in bytes and must be a whole number."
        ),
        &enclosure_length/1
      ),
      rule(
        "apple.enclosure.url",
        :warning,
        @requirements,
        dgettext(
          "rules",
          "The enclosure url must be an http(s) URL without non-ASCII characters."
        ),
        &enclosure_url/1
      ),
      rule(
        "apple.enclosure.extension",
        :warning,
        @tags,
        dgettext(
          "rules",
          "The enclosure url must end in the full file extension (%{extensions}); " <>
            "Apple uses it to decide whether the content appears in the directory.",
          extensions: Enum.join(@media_extensions, ", ")
        ),
        &enclosure_extension/1
      ),
      rule(
        "apple.enclosure.adts",
        :info,
        @requirements,
        dgettext(
          "rules",
          "AAC in the ADTS format (.aac, audio/aac) is accepted, but Apple recommends AAC " <>
            "in an MP4 container (.m4a) for efficient streaming and accurate seeking."
        ),
        &enclosure_adts/1
      ),
      rule(
        "apple.enclosure.type.format",
        :error,
        @requirements,
        dgettext("rules", "The enclosure type must be a MIME type such as audio/mpeg."),
        &enclosure_type_format/1
      ),
      rule(
        "apple.enclosure.type.supported",
        :warning,
        @requirements,
        dgettext(
          "rules",
          "Apple Podcasts supports the enclosure types %{types} " <>
            "(plus AAC in ADTS, audio/aac); other types are ignored.",
          types: Enum.join(@media_types, ", ")
        ),
        &enclosure_type_supported/1
      ),
      rule(
        "apple.item.episode_type",
        :warning,
        @tags,
        dgettext("rules", "<itunes:episodeType> must be full, trailer or bonus."),
        &item_episode_type/1
      ),
      rule(
        "apple.item.numbering",
        :warning,
        @tags,
        dgettext("rules", "<itunes:episode> and <itunes:season> must be positive whole numbers."),
        &item_numbering/1
      ),
      rule(
        "apple.item.numbering.serial",
        :error,
        @tags,
        dgettext(
          "rules",
          "A serial show (<itunes:type>serial) needs an <itunes:episode> number on every full episode."
        ),
        &item_numbering_serial/1
      ),
      rule(
        "apple.item.numbering.duplicates",
        :warning,
        @tags,
        dgettext(
          "rules",
          "Two full episodes shouldn't share the same season and episode number."
        ),
        &item_numbering_duplicates/1
      ),
      rule(
        "apple.item.numbering.consistency",
        :info,
        @tags,
        dgettext(
          "rules",
          "If some full episodes carry an <itunes:episode> number, the others should too, " <>
            "otherwise apps can't order them reliably."
        ),
        &item_numbering_consistency/1
      ),
      rule(
        "apple.item.transcript",
        :warning,
        @tags,
        dgettext("rules", "A <podcast:transcript> needs a url and a type of %{types}.",
          types: Enum.join(@transcript_types, ", ")
        ),
        &item_transcript/1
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
  defp with_channel(%Feed{channel: nil}, _fun), do: :not_applicable
  defp with_channel(%Feed{channel: channel}, fun), do: fun.(channel)

  # A rule with nothing to look at (no episodes, an optional tag that isn't
  # there, ...) is not applicable rather than passed.
  defp if_any([], _fun), do: :not_applicable
  defp if_any(things, fun), do: fun.(things)

  defp numbered_items(%Feed{items: items}), do: Enum.with_index(items, 1)

  ## Channel

  defp namespace(%Feed{root: root} = feed) do
    with_channel(feed, fn _channel ->
      case Feed.attr(root, :"xmlns:itunes") do
        @itunes_namespace ->
          []

        nil ->
          [dgettext("rules", "The <rss> element has no xmlns:itunes declaration.")]

        other ->
          [
            dgettext("rules", "xmlns:itunes is %{value}, expected %{expected}.",
              value: inspect(other),
              expected: inspect(@itunes_namespace)
            )
          ]
      end
    end)
  end

  defp channel_image(feed) do
    with_channel(feed, fn channel ->
      image = Feed.child(channel, :"itunes:image")

      if blank?(Feed.attr(image, :href)),
        do: [dgettext("rules", "Channel has no <itunes:image> with an href.")],
        else: []
    end)
  end

  defp image_format(feed) do
    with_channel(feed, fn channel ->
      episodes =
        for {item, index} <- numbered_items(feed),
            do:
              {dgettext("rules", "Item %{index} artwork", index: index),
               Feed.attr(Feed.child(item, :"itunes:image"), :href)}

      [
        {dgettext("rules", "Artwork"), Feed.attr(Feed.child(channel, :"itunes:image"), :href)}
        | episodes
      ]
      |> Enum.reject(fn {_label, href} -> blank?(href) end)
      |> if_any(&Enum.flat_map(&1, fn {label, href} -> image_extension_problems(label, href) end))
    end)
  end

  defp image_extension_problems(label, href) do
    with false <- blank?(href),
         extension when extension != "" <- href |> URI.parse() |> Map.get(:path) |> ext(),
         false <- extension in @image_extensions do
      [
        dgettext(
          "rules",
          "%{label} %{href} has the extension %{extension}, expected .jpg, .jpeg or .png.",
          label: label,
          href: href,
          extension: extension
        )
      ]
    else
      _ -> []
    end
  end

  defp ext(nil), do: ""
  defp ext(path), do: path |> Path.extname() |> String.downcase()

  defp channel_language(feed) do
    with_channel(feed, fn channel ->
      case Feed.text(Feed.child(channel, :language)) do
        nil ->
          [dgettext("rules", "Channel has no <language>.")]

        language ->
          if language =~ ~r/^[a-z]{2,3}(-[a-z0-9]+)*$/i,
            do: [],
            else: [
              dgettext(
                "rules",
                "<language> is %{value}, expected an ISO 639 code such as en or de-AT.",
                value: inspect(language)
              )
            ]
      end
    end)
  end

  defp channel_category_missing(feed) do
    with_channel(feed, fn channel ->
      if Feed.children(channel, :"itunes:category") == [],
        do: [dgettext("rules", "Channel has no <itunes:category>.")],
        else: []
    end)
  end

  defp channel_category_count(feed) do
    with_channel(feed, fn channel ->
      case length(Feed.children(channel, :"itunes:category")) do
        0 ->
          :not_applicable

        n when n > 2 ->
          [
            dgettext("rules", "Channel has %{count} categories, Apple only lists a show in two.",
              count: n
            )
          ]

        _ ->
          []
      end
    end)
  end

  defp channel_category_taxonomy(feed) do
    with_channel(feed, fn channel ->
      taxonomy = AppleCategories.all()

      if_any(Feed.children(channel, :"itunes:category"), fn categories ->
        for category <- categories,
            name = Feed.attr(category, :text),
            detail <- category_problems(taxonomy, name, category),
            do: detail
      end)
    end)
  end

  defp category_problems(taxonomy, name, category) do
    case Map.fetch(taxonomy, name) do
      :error ->
        [dgettext("rules", "%{name} is not an Apple Podcasts category.", name: inspect(name))]

      {:ok, subcategories} ->
        for sub <- Feed.children(category, :"itunes:category"),
            sub_name = Feed.attr(sub, :text),
            sub_name not in subcategories,
            do:
              dgettext("rules", "%{sub} is not a subcategory of %{name}.",
                sub: inspect(sub_name),
                name: inspect(name)
              )
    end
  end

  defp channel_explicit(feed) do
    with_channel(feed, fn channel ->
      case Feed.text(Feed.child(channel, :"itunes:explicit")) do
        nil ->
          [dgettext("rules", "Channel has no <itunes:explicit>.")]

        value ->
          if String.downcase(value) in ["true", "false"],
            do: [],
            else: [
              dgettext("rules", "<itunes:explicit> is %{value}, expected \"true\" or \"false\".",
                value: inspect(value)
              )
            ]
      end
    end)
  end

  defp channel_type(feed) do
    with_channel(feed, fn channel ->
      case Feed.text(Feed.child(channel, :"itunes:type")) do
        nil ->
          :not_applicable

        type ->
          if String.downcase(type) in @show_types,
            do: [],
            else: [
              dgettext("rules", "<itunes:type> is %{value}, expected episodic or serial.",
                value: inspect(type)
              )
            ]
      end
    end)
  end

  defp description_length(feed) do
    with_channel(feed, fn channel ->
      show = Feed.text(Feed.child(channel, :description))

      episodes =
        for {item, index} <- numbered_items(feed),
            text = Feed.text(Feed.child(item, :description)),
            do: {index, text}

      if show == nil and episodes == [] do
        :not_applicable
      else
        show_problems =
          if show && byte_size(show) > @channel_description_bytes,
            do: [
              dgettext("rules", "Channel <description> is %{bytes} bytes, the limit is %{limit}.",
                bytes: byte_size(show),
                limit: @channel_description_bytes
              )
            ],
            else: []

        show_problems ++
          for {index, text} <- episodes,
              String.length(text) > @item_description_characters,
              do:
                dgettext(
                  "rules",
                  "Item %{index}: <description> is %{characters} characters, the limit is %{limit}.",
                  index: index,
                  characters: String.length(text),
                  limit: @item_description_characters
                )
      end
    end)
  end

  defp short_text_length(feed) do
    with_channel(feed, fn channel ->
      [
        {dgettext("rules", "Channel"), channel}
        | for({item, index} <- numbered_items(feed), do: {item_label(index), item})
      ]
      |> Enum.flat_map(fn {label, parent} ->
        for tag <- @short_text_tags,
            node <- Feed.children(parent, tag),
            text = Feed.text(node),
            String.length(text) > @short_text_characters,
            do:
              dgettext(
                "rules",
                "%{label}: <%{tag}> is %{characters} characters, the limit is %{limit}.",
                label: label,
                tag: tag,
                characters: String.length(text),
                limit: @short_text_characters
              )
      end)
    end)
  end

  defp block_complete(feed) do
    with_channel(feed, fn channel ->
      parents = [
        {dgettext("rules", "Channel"), channel}
        | for({item, index} <- numbered_items(feed), do: {item_label(index), item})
      ]

      values =
        for {label, parent} <- parents,
            tag <- [:"itunes:block", :"itunes:complete"],
            node <- Feed.children(parent, tag),
            value = Feed.text(node),
            do: {label, tag, value}

      if_any(values, fn values ->
        for {label, tag, value} <- values,
            String.downcase(value) not in ["yes", "no"],
            do:
              dgettext("rules", "%{label}: <%{tag}> is %{value}, only Yes has an effect.",
                label: label,
                tag: tag,
                value: inspect(value)
              )
      end)
    end)
  end

  defp channel_episodes(feed) do
    with_channel(feed, fn _channel ->
      if feed.items == [], do: [dgettext("rules", "The feed has no episodes.")], else: []
    end)
  end

  ## Items

  defp item_title(feed) do
    if_any(numbered_items(feed), fn items ->
      for {item, index} <- items,
          Feed.text(Feed.child(item, :title)) == nil,
          do: dgettext("rules", "Item %{index} has no <title>.", index: index)
    end)
  end

  defp item_pubdate(feed) do
    if_any(numbered_items(feed), fn items ->
      for {item, index} <- items,
          detail <- pubdate_problem(index, Feed.text(Feed.child(item, :pubDate))),
          do: detail
    end)
  end

  defp pubdate_problem(index, nil),
    do: [dgettext("rules", "Item %{index} has no <pubDate>.", index: index)]

  defp pubdate_problem(index, date) do
    if date =~ @rfc2822_date,
      do: [],
      else: [
        dgettext("rules", "Item %{index}: <pubDate> %{value} is not in RFC 2822 format.",
          index: index,
          value: inspect(date)
        )
      ]
  end

  defp item_explicit(feed) do
    values =
      for {item, index} <- numbered_items(feed),
          value = Feed.text(Feed.child(item, :"itunes:explicit")),
          do: {index, value}

    if_any(values, fn values ->
      for {index, value} <- values,
          String.downcase(value) not in ["true", "false"],
          do:
            dgettext(
              "rules",
              "Item %{index}: <itunes:explicit> is %{value}, expected \"true\" or \"false\".",
              index: index,
              value: inspect(value)
            )
    end)
  end

  defp item_guid(feed) do
    if_any(numbered_items(feed), fn items ->
      for {item, index} <- items,
          Feed.text(Feed.child(item, :guid)) == nil,
          do: dgettext("rules", "Item %{index} has no <guid>.", index: index)
    end)
  end

  defp item_guid_unique(feed) do
    guids =
      for {item, index} <- numbered_items(feed),
          guid = Feed.text(Feed.child(item, :guid)),
          do: {guid, index}

    # uniqueness needs at least two guids to compare
    case guids do
      [] ->
        :not_applicable

      [_one] ->
        :not_applicable

      guids ->
        guids
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
        |> Enum.filter(fn {_guid, indexes} -> length(indexes) > 1 end)
        |> Enum.map(fn {guid, indexes} ->
          dgettext("rules", "The guid %{guid} is used by items %{indexes}.",
            guid: inspect(guid),
            indexes: Enum.join(indexes, ", ")
          )
        end)
    end
  end

  defp item_enclosure(feed) do
    if_any(numbered_items(feed), fn items ->
      for {item, index} <- items,
          detail <- enclosure_count_problem(index, length(Feed.children(item, :enclosure))),
          do: detail
    end)
  end

  defp enclosure_count_problem(_index, 1), do: []

  defp enclosure_count_problem(index, 0),
    do: [dgettext("rules", "Item %{index} has no <enclosure>.", index: index)]

  defp enclosure_count_problem(index, n),
    do: [
      dgettext("rules", "Item %{index} has %{count} enclosures, Apple needs exactly one.",
        index: index,
        count: n
      )
    ]

  defp enclosures(feed) do
    for {item, index} <- numbered_items(feed),
        enclosure <- Feed.children(item, :enclosure),
        do: {enclosure, index}
  end

  defp enclosure_length(feed) do
    if_any(enclosures(feed), fn enclosures ->
      for {enclosure, index} <- enclosures,
          length = Feed.attr(enclosure, :length),
          not blank?(length),
          not (length =~ ~r/^\d+$/),
          do:
            dgettext("rules", "Item %{index}: enclosure length %{value} is not a whole number.",
              index: index,
              value: inspect(length)
            )
    end)
  end

  defp enclosure_url(feed) do
    if_any(enclosures(feed), fn enclosures ->
      for {enclosure, index} <- enclosures,
          url = Feed.attr(enclosure, :url),
          not blank?(url),
          detail <- url_problems(url, index),
          do: detail
    end)
  end

  defp url_problems(url, index) do
    scheme = url |> URI.parse() |> Map.get(:scheme)

    [
      if(scheme in ["http", "https"],
        do: nil,
        else:
          dgettext("rules", "Item %{index}: enclosure url %{url} is not an http(s) URL.",
            index: index,
            url: inspect(url)
          )
      ),
      if(url =~ ~r/[^\x00-\x7F]/,
        do:
          dgettext("rules", "Item %{index}: enclosure url contains non-ASCII characters.",
            index: index
          ),
        else: nil
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp enclosure_extension(feed) do
    if_any(enclosures(feed), fn enclosures ->
      for {enclosure, index} <- enclosures,
          url = Feed.attr(enclosure, :url),
          not blank?(url),
          extension = url |> URI.parse() |> Map.get(:path) |> ext(),
          extension not in [@adts_extension | @media_extensions],
          do: extension_problem(index, url, extension)
    end)
  end

  defp enclosure_adts(feed) do
    if_any(enclosures(feed), fn enclosures ->
      for {enclosure, index} <- enclosures,
          type = String.downcase(Feed.attr(enclosure, :type) || ""),
          extension = (Feed.attr(enclosure, :url) || "") |> URI.parse() |> Map.get(:path) |> ext(),
          type == @adts_type or extension == @adts_extension,
          do: dgettext("rules", "Item %{index}: the enclosure looks like ADTS AAC.", index: index)
    end)
  end

  defp enclosure_type_format(feed) do
    if_any(enclosures(feed), fn enclosures ->
      for {enclosure, index} <- enclosures,
          type = Feed.attr(enclosure, :type),
          not blank?(type),
          not (type =~ ~r/^[a-z0-9][a-z0-9!#$&^_.+-]*\/[a-z0-9][a-z0-9!#$&^_.+-]*$/i),
          do:
            dgettext("rules", "Item %{index}: enclosure type %{type} is not a MIME type.",
              index: index,
              type: inspect(type)
            )
    end)
  end

  defp enclosure_type_supported(feed) do
    if_any(enclosures(feed), fn enclosures ->
      for {enclosure, index} <- enclosures,
          type = Feed.attr(enclosure, :type),
          not blank?(type),
          String.downcase(type) not in [@adts_type | @media_types],
          type =~ ~r/\//,
          do:
            dgettext(
              "rules",
              "Item %{index}: enclosure type %{type} is not one Apple Podcasts plays.",
              index: index,
              type: inspect(type)
            )
    end)
  end

  defp item_episode_type(feed) do
    types =
      for {item, index} <- numbered_items(feed),
          type = Feed.text(Feed.child(item, :"itunes:episodeType")),
          do: {index, type}

    if_any(types, fn types ->
      for {index, type} <- types,
          type not in @episode_types,
          do:
            dgettext(
              "rules",
              "Item %{index}: <itunes:episodeType> is %{value}, expected full, trailer or bonus.",
              index: index,
              value: inspect(type)
            )
    end)
  end

  defp item_numbering(feed) do
    values =
      for {item, index} <- numbered_items(feed),
          tag <- [:"itunes:episode", :"itunes:season"],
          value = Feed.text(Feed.child(item, tag)),
          do: {index, tag, value}

    if_any(values, fn values ->
      for {index, tag, value} <- values,
          not (value =~ ~r/^[1-9]\d*$/),
          do:
            dgettext(
              "rules",
              "Item %{index}: <%{tag}> is %{value}, expected a positive whole number.",
              index: index,
              tag: tag,
              value: inspect(value)
            )
    end)
  end

  defp item_numbering_serial(feed) do
    with_channel(feed, fn channel ->
      if String.downcase(Feed.text(Feed.child(channel, :"itunes:type")) || "") == "serial" do
        for {item, index} <- full_episodes(feed),
            Feed.text(Feed.child(item, :"itunes:episode")) == nil,
            do: dgettext("rules", "Item %{index} has no <itunes:episode>.", index: index)
      else
        :not_applicable
      end
    end)
  end

  defp item_transcript(feed) do
    transcripts =
      for {item, index} <- numbered_items(feed),
          transcript <- Feed.children(item, :"podcast:transcript"),
          do: {index, transcript}

    if_any(transcripts, fn transcripts ->
      for {index, transcript} <- transcripts,
          detail <- transcript_problems(index, transcript),
          do: detail
    end)
  end

  defp transcript_problems(index, transcript) do
    type = Feed.attr(transcript, :type)

    [
      if(blank?(Feed.attr(transcript, :url)),
        do: dgettext("rules", "Item %{index}: <podcast:transcript> has no url.", index: index),
        else: nil
      ),
      if(type not in @transcript_types,
        do:
          dgettext(
            "rules",
            "Item %{index}: <podcast:transcript> type is %{type}, expected %{types}.",
            index: index,
            type: inspect(type),
            types: Enum.join(@transcript_types, ", ")
          ),
        else: nil
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  # Trailers and bonus episodes are allowed to reuse or skip numbers.
  defp full_episodes(feed) do
    for {item, index} <- numbered_items(feed),
        Feed.text(Feed.child(item, :"itunes:episodeType")) in [nil, "full"],
        do: {item, index}
  end

  defp item_numbering_duplicates(feed) do
    numbers =
      for {item, index} <- full_episodes(feed),
          episode = Feed.text(Feed.child(item, :"itunes:episode")),
          do: {{Feed.text(Feed.child(item, :"itunes:season")), episode}, index}

    # duplicates need at least two numbered episodes to compare
    case numbers do
      [] ->
        :not_applicable

      [_one] ->
        :not_applicable

      numbers ->
        numbers
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
        |> Enum.filter(fn {_key, indexes} -> length(indexes) > 1 end)
        |> Enum.map(fn {{season, episode}, indexes} ->
          duplicate_problem(Enum.join(indexes, ", "), season, episode)
        end)
    end
  end

  defp item_numbering_consistency(feed) do
    {numbered, unnumbered} =
      feed
      |> full_episodes()
      |> Enum.split_with(fn {item, _index} ->
        Feed.text(Feed.child(item, :"itunes:episode")) != nil
      end)

    cond do
      numbered == [] ->
        :not_applicable

      unnumbered == [] ->
        []

      true ->
        indexes = unnumbered |> Enum.map(&elem(&1, 1)) |> Enum.take(5) |> Enum.join(", ")
        [consistency_problem(length(numbered), length(unnumbered), indexes)]
    end
  end

  defp item_label(index), do: dgettext("rules", "Item %{index}", index: index)

  defp extension_problem(index, url, ""),
    do:
      dgettext("rules", "Item %{index}: enclosure url %{url} has no file extension.",
        index: index,
        url: inspect(url)
      )

  defp extension_problem(index, url, extension),
    do:
      dgettext("rules", "Item %{index}: enclosure url %{url} ends in %{extension}.",
        index: index,
        url: inspect(url),
        extension: extension
      )

  defp duplicate_problem(indexes, nil, episode),
    do:
      dgettext("rules", "Items %{indexes} all claim episode %{episode}.",
        indexes: indexes,
        episode: episode
      )

  defp duplicate_problem(indexes, season, episode),
    do:
      dgettext("rules", "Items %{indexes} all claim season %{season}, episode %{episode}.",
        indexes: indexes,
        season: season,
        episode: episode
      )

  defp consistency_problem(numbered, unnumbered, indexes) when unnumbered > 5 do
    dgettext(
      "rules",
      "%{numbered} full episodes have <itunes:episode>, %{unnumbered} don't " <>
        "(items %{indexes} and %{more} more).",
      numbered: numbered,
      unnumbered: unnumbered,
      indexes: indexes,
      more: unnumbered - 5
    )
  end

  defp consistency_problem(numbered, unnumbered, indexes) do
    dgettext(
      "rules",
      "%{numbered} full episodes have <itunes:episode>, %{unnumbered} don't (items %{indexes}).",
      numbered: numbered,
      unnumbered: unnumbered,
      indexes: indexes
    )
  end

  defp blank?(value), do: value in [nil, ""]
end
