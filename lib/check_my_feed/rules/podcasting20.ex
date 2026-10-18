defmodule CheckMyFeed.Rules.Podcasting20 do
  @moduledoc """
  Rules from the Podcasting 2.0 namespace (podcastindex.org/namespace/1.0).

  The whole namespace is optional, so only the tags a feed actually uses are
  checked; the two hints about recommended tags (`guid`, `locked`) only show
  up for feeds that already use the namespace. Nothing is downloaded, so
  transcript and chapters files aren't verified.

  The spec asks apps to support other prefixes than `podcast:`, so the prefix
  is taken from the namespace declaration on `<rss>`.
  """

  alias CheckMyFeed.{Feed, Rule}

  @namespaces [
    "https://podcastindex.org/namespace/1.0",
    "https://github.com/Podcastindex-org/podcast-namespace/blob/main/docs/1.0.md"
  ]
  @spec_base "https://github.com/Podcastindex-org/podcast-namespace/blob/main/docs/"

  @uuid ~r/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  @email ~r/^[^@\s]+@[^@\s]+$/
  @integer ~r/^\d+$/
  @decimal ~r/^\d+(\.\d+)?$/
  @geo ~r/^geo:-?\d+(\.\d+)?,-?\d+(\.\d+)?(,-?\d+(\.\d+)?)?(;.*)?$/i
  @osm ~r/^[NWR]\d+(#\d+)?$/
  @country ~r/^[A-Za-z]{2}$/
  @rfc2822_date ~r/^(?:[A-Za-z]{3},\s*)?\d{1,2}\s+[A-Za-z]{3}\s+\d{2,4}\s+\d{2}:\d{2}(?::\d{2})?\s+(?:[+-]\d{4}|[A-Za-z]{1,5})$/

  @mediums ~w(podcast music video film audiobook newsletter blog publisher course)
  @list_mediums Enum.map(@mediums, &(&1 <> "L")) ++ ["mixed"]
  @location_rels ["subject", "creator"]
  @integrity_types ["sri", "pgp-signature"]
  @chapters_type "application/json+chapters"

  @single_in_channel ~w(guid locked medium license)
  @single_in_item ~w(chapters season episode license)

  # {local tag name, where it may appear, attribute or :text, character limit}
  @length_limits [
    {"funding", :both, :text, 128},
    {"person", :both, :text, 128},
    {"location", :both, :text, 128},
    {"license", :both, :text, 128},
    {"soundbite", :items, :text, 128},
    {"trailer", :channel, :text, 128},
    {"season", :items, :name, 128},
    {"episode", :items, :display, 32},
    {"alternateEnclosure", :items, :title, 32},
    {"alternateEnclosure", :items, :rel, 32}
  ]

  # {local tag name, where it may appear, attribute holding a link}
  @link_attributes [
    {"funding", :both, :url},
    {"transcript", :items, :url},
    {"chapters", :items, :url},
    {"person", :both, :img},
    {"person", :both, :href},
    {"trailer", :channel, :url},
    {"license", :both, :url}
  ]

  def rules do
    [
      rule(
        "p20.namespace",
        :error,
        "1.0.md",
        "A feed using Podcasting 2.0 tags must declare the namespace on <rss>: " <>
          "xmlns:podcast=\"#{hd(@namespaces)}\". Without it apps may ignore every podcast: tag.",
        &namespace/1
      ),
      rule(
        "p20.guid.missing",
        :info,
        "tags/guid.md",
        "<podcast:guid> gives the show an identifier that stays the same when it moves " <>
          "to another host. It's generated once from the feed URL and then kept.",
        &guid_missing/1
      ),
      rule(
        "p20.guid",
        :error,
        "tags/guid.md",
        "<podcast:guid> must be a UUID version 5 (36 characters with four hyphens).",
        &guid/1
      ),
      rule(
        "p20.locked.missing",
        :info,
        "tags/locked.md",
        "<podcast:locked>yes</podcast:locked> tells other hosting platforms not to " <>
          "import the feed, which protects the show against being taken over.",
        &locked_missing/1
      ),
      rule(
        "p20.locked",
        :error,
        "tags/locked.md",
        "<podcast:locked> must be \"yes\" or \"no\"; its optional owner attribute is an email address.",
        &locked/1
      ),
      rule(
        "p20.single",
        :error,
        "1.0.md",
        "Some tags may appear only once: guid, locked and medium in the channel; " <>
          "chapters, season and episode in an item; license once per channel or item.",
        &single/1
      ),
      rule(
        "p20.funding",
        :error,
        "tags/funding.md",
        "<podcast:funding> needs a url and a text that apps show next to the link.",
        &funding/1
      ),
      rule(
        "p20.transcript",
        :error,
        "tags/transcript.md",
        "<podcast:transcript> needs a url and a type (the transcript's mime type).",
        &transcript/1
      ),
      rule(
        "p20.chapters",
        :error,
        "tags/chapters.md",
        "<podcast:chapters> needs a url and a type.",
        &chapters/1
      ),
      rule(
        "p20.chapters.type",
        :info,
        "tags/chapters.md",
        "The preferred chapters format is JSON, type \"#{@chapters_type}\".",
        &chapters_type/1
      ),
      rule(
        "p20.person",
        :error,
        "tags/person.md",
        "<podcast:person> needs the person's name or alias as its text.",
        &person/1
      ),
      rule(
        "p20.season",
        :error,
        "tags/season.md",
        "<podcast:season> must contain the season number as a whole number.",
        &season/1
      ),
      rule(
        "p20.episode",
        :error,
        "tags/episode.md",
        "<podcast:episode> must contain the episode number, a decimal number such as 12 or 100.5.",
        &episode/1
      ),
      rule(
        "p20.soundbite",
        :error,
        "tags/soundbite.md",
        "<podcast:soundbite> needs startTime and duration, both in seconds.",
        &soundbite/1
      ),
      rule(
        "p20.soundbite.duration",
        :info,
        "tags/soundbite.md",
        "A soundbite is recommended to last between 15 and 120 seconds.",
        &soundbite_duration/1
      ),
      rule(
        "p20.location",
        :error,
        "tags/location.md",
        "<podcast:location> needs a human readable location as its text.",
        &location/1
      ),
      rule(
        "p20.location.attributes",
        :warning,
        "tags/location.md",
        "<podcast:location> attributes: rel is \"subject\" or \"creator\", geo a geo URI " <>
          "(geo:latitude,longitude), osm an OpenStreetMap id such as R113314, country a " <>
          "two-letter ISO 3166-1 code.",
        &location_attributes/1
      ),
      rule(
        "p20.license",
        :error,
        "tags/license.md",
        "<podcast:license> needs a license identifier (or a custom license's name) as its text.",
        &license/1
      ),
      rule(
        "p20.medium",
        :error,
        "tags/medium.md",
        "<podcast:medium> must be one of: " <> Enum.join(@mediums ++ @list_mediums, ", ") <> ".",
        &medium/1
      ),
      rule(
        "p20.trailer",
        :error,
        "tags/trailer.md",
        "<podcast:trailer> needs a title as its text, a url and a pubdate in RFC 2822 " <>
          "format; season and length, if given, are numbers.",
        &trailer/1
      ),
      rule(
        "p20.alternate_enclosure",
        :error,
        "tags/alternate-enclosure.md",
        "<podcast:alternateEnclosure> needs a type and at least one <podcast:source> with a " <>
          "uri; an optional, single <podcast:integrity> has a type (sri or pgp-signature) and a value.",
        &alternate_enclosure/1
      ),
      rule(
        "p20.value",
        :error,
        "tags/value.md",
        "<podcast:value> needs a type, a method and at least one <podcast:valueRecipient> " <>
          "with type, address and split (a whole number of shares).",
        &value/1
      ),
      rule(
        "p20.text.length",
        :warning,
        "1.0.md",
        "Aggregators may cut texts longer than the spec's limits: 128 characters for most " <>
          "texts, 32 for episode display, alternateEnclosure title and rel.",
        &text_length/1
      ),
      rule(
        "p20.https",
        :warning,
        "1.0.md",
        "The namespace asks for https: links in its tags, not http:.",
        &https/1
      )
    ]
  end

  defp rule(id, severity, spec_path, description, check) do
    %Rule{
      id: id,
      standard: :podcasting20,
      severity: severity,
      description: description,
      spec_url: @spec_base <> spec_path,
      check: check
    }
  end

  defp if_any([], _fun), do: :not_applicable
  defp if_any(things, fun), do: fun.(things)

  ## Namespace and prefix

  defp declared_prefix(%Feed{root: root}) do
    Enum.find_value(root.attr, fn {key, value} ->
      key = Atom.to_string(key)

      if String.starts_with?(key, "xmlns:") and value in @namespaces,
        do: String.slice(key, 6..-1//1)
    end)
  end

  defp prefix(feed), do: declared_prefix(feed) || "podcast"

  # Tag names are compared as strings: building atoms from a feed's prefix
  # would grow the atom table with every odd feed.
  defp tags(nil, _feed, _local), do: []

  defp tags(node, feed, local) do
    name = prefix(feed) <> ":" <> local
    Enum.filter(node.value, &(is_map(&1) and Atom.to_string(&1.name) == name))
  end

  defp tag_name(feed, local), do: "<#{prefix(feed)}:#{local}>"

  # [{label, tag}] for a tag in the channel, the items or both.
  defp occurrences(feed, local, where) do
    channel =
      if where in [:channel, :both],
        do: for(tag <- tags(feed.channel, feed, local), do: {"Channel", tag}),
        else: []

    items =
      if where in [:items, :both],
        do:
          for(
            {item, index} <- Enum.with_index(feed.items, 1),
            tag <- tags(item, feed, local),
            do: {"Item #{index}", tag}
          ),
        else: []

    channel ++ items
  end

  defp uses_namespace?(feed) do
    declared_prefix(feed) != nil or uses_prefix?(feed.root, "podcast:")
  end

  defp uses_prefix?(%{name: name, value: value}, prefix) do
    String.starts_with?(Atom.to_string(name), prefix) or
      Enum.any?(value, &(is_map(&1) and uses_prefix?(&1, prefix)))
  end

  defp namespace(feed) do
    cond do
      declared_prefix(feed) ->
        []

      uses_prefix?(feed.root, "podcast:") ->
        case Feed.attr(feed.root, :"xmlns:podcast") do
          nil ->
            [
              "The feed uses podcast: tags but the <rss> element has no xmlns:podcast declaration."
            ]

          other ->
            ["xmlns:podcast is #{inspect(other)}, expected #{inspect(hd(@namespaces))}."]
        end

      true ->
        :not_applicable
    end
  end

  ## Channel

  defp guid_missing(feed), do: recommended(feed, "guid")
  defp locked_missing(feed), do: recommended(feed, "locked")

  defp recommended(%Feed{channel: nil}, _local), do: :not_applicable

  defp recommended(feed, local) do
    cond do
      not uses_namespace?(feed) -> :not_applicable
      tags(feed.channel, feed, local) == [] -> ["The channel has no #{tag_name(feed, local)}."]
      true -> []
    end
  end

  defp guid(feed) do
    if_any(occurrences(feed, "guid", :channel), fn guids ->
      for {_label, tag} <- guids, detail <- guid_problems(feed, Feed.text(tag)), do: detail
    end)
  end

  defp guid_problems(feed, nil), do: ["#{tag_name(feed, "guid")} is empty."]

  defp guid_problems(feed, value) do
    cond do
      not (value =~ @uuid) ->
        ["#{tag_name(feed, "guid")} #{inspect(value)} is not a UUID."]

      String.at(value, 14) != "5" ->
        ["#{tag_name(feed, "guid")} #{inspect(value)} is not a version 5 UUID."]

      true ->
        []
    end
  end

  defp locked(feed) do
    if_any(occurrences(feed, "locked", :channel), fn locks ->
      for {_label, tag} <- locks, detail <- locked_problems(feed, tag), do: detail
    end)
  end

  defp locked_problems(feed, tag) do
    value = Feed.text(tag)
    owner = Feed.attr(tag, :owner)

    [
      if(value == nil or String.downcase(value) not in ["yes", "no"],
        do: "#{tag_name(feed, "locked")} is #{inspect(value)}, expected \"yes\" or \"no\"."
      ),
      if(owner != nil and not (owner =~ @email),
        do: "#{tag_name(feed, "locked")} owner #{inspect(owner)} is not an email address."
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp single(feed) do
    parents =
      [{"Channel", feed.channel, @single_in_channel}] ++
        for(
          {item, index} <- Enum.with_index(feed.items, 1),
          do: {"Item #{index}", item, @single_in_item}
        )

    counts =
      for {label, node, locals} <- parents,
          local <- locals,
          count = length(tags(node, feed, local)),
          count > 0,
          do: {label, local, count}

    if_any(counts, fn counts ->
      for {label, local, count} <- counts,
          count > 1,
          do: "#{label} has #{count} #{tag_name(feed, local)} elements, only one is allowed."
    end)
  end

  defp medium(feed) do
    if_any(occurrences(feed, "medium", :channel), fn mediums ->
      for {_label, tag} <- mediums,
          value = Feed.text(tag) || "",
          value not in (@mediums ++ @list_mediums),
          do: "#{tag_name(feed, "medium")} is #{inspect(value)}, which isn't a known medium."
    end)
  end

  defp trailer(feed) do
    if_any(occurrences(feed, "trailer", :channel), fn trailers ->
      for {label, tag} <- trailers, detail <- trailer_problems(feed, label, tag), do: detail
    end)
  end

  defp trailer_problems(feed, label, tag) do
    name = tag_name(feed, "trailer")
    pubdate = Feed.attr(tag, :pubdate)
    season = Feed.attr(tag, :season)
    length = Feed.attr(tag, :length)

    [
      if(Feed.text(tag) == nil, do: "#{label}: #{name} has no title."),
      if(blank?(Feed.attr(tag, :url)), do: "#{label}: #{name} has no url."),
      cond do
        blank?(pubdate) ->
          "#{label}: #{name} has no pubdate."

        not (pubdate =~ @rfc2822_date) ->
          "#{label}: #{name} pubdate #{inspect(pubdate)} is not in RFC 2822 format."

        true ->
          nil
      end,
      if(season != nil and not (season =~ @integer),
        do: "#{label}: #{name} season #{inspect(season)} is not a whole number."
      ),
      if(length != nil and not (length =~ @integer),
        do: "#{label}: #{name} length #{inspect(length)} is not a number of bytes."
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  ## Channel or items

  defp funding(feed) do
    if_any(occurrences(feed, "funding", :both), fn fundings ->
      for {label, tag} <- fundings,
          detail <- [
            if(blank?(Feed.attr(tag, :url)),
              do: "#{label}: #{tag_name(feed, "funding")} has no url."
            ),
            if(Feed.text(tag) == nil,
              do: "#{label}: #{tag_name(feed, "funding")} has no text to show next to the link."
            )
          ],
          detail != nil,
          do: detail
    end)
  end

  defp person(feed) do
    if_any(occurrences(feed, "person", :both), fn people ->
      for {label, tag} <- people,
          Feed.text(tag) == nil,
          do: "#{label}: #{tag_name(feed, "person")} has no name."
    end)
  end

  defp location(feed) do
    if_any(occurrences(feed, "location", :both), fn locations ->
      for {label, tag} <- locations,
          Feed.text(tag) == nil,
          do: "#{label}: #{tag_name(feed, "location")} has no text."
    end)
  end

  defp location_attributes(feed) do
    if_any(occurrences(feed, "location", :both), fn locations ->
      for {label, tag} <- locations,
          {attribute, valid?} <- [
            rel: &(&1 in @location_rels),
            geo: &(&1 =~ @geo),
            osm: &(&1 =~ @osm),
            country: &(&1 =~ @country)
          ],
          value = Feed.attr(tag, attribute),
          value != nil and not valid?.(value),
          do:
            "#{label}: #{tag_name(feed, "location")} #{attribute} #{inspect(value)} is not valid."
    end)
  end

  defp license(feed) do
    if_any(occurrences(feed, "license", :both), fn licenses ->
      for {label, tag} <- licenses,
          Feed.text(tag) == nil,
          do: "#{label}: #{tag_name(feed, "license")} has no license identifier."
    end)
  end

  defp value(feed) do
    if_any(occurrences(feed, "value", :both), fn values ->
      for {label, tag} <- values, detail <- value_problems(feed, label, tag), do: detail
    end)
  end

  defp value_problems(feed, label, tag) do
    name = tag_name(feed, "value")
    recipients = tags(tag, feed, "valueRecipient")

    own =
      [
        if(blank?(Feed.attr(tag, :type)), do: "#{label}: #{name} has no type."),
        if(blank?(Feed.attr(tag, :method)), do: "#{label}: #{name} has no method."),
        if(recipients == [],
          do: "#{label}: #{name} has no #{tag_name(feed, "valueRecipient")}."
        )
      ]

    recipient_problems =
      for {recipient, index} <- Enum.with_index(recipients, 1),
          detail <- [
            if(blank?(Feed.attr(recipient, :type)), do: "has no type"),
            if(blank?(Feed.attr(recipient, :address)), do: "has no address"),
            if(not ((Feed.attr(recipient, :split) || "") =~ @integer),
              do: "split #{inspect(Feed.attr(recipient, :split))} is not a whole number"
            )
          ],
          detail != nil,
          do: "#{label}: #{tag_name(feed, "valueRecipient")} #{index} #{detail}."

    Enum.reject(own, &is_nil/1) ++ recipient_problems
  end

  ## Items

  defp transcript(feed) do
    if_any(occurrences(feed, "transcript", :items), fn transcripts ->
      for {label, tag} <- transcripts,
          {attribute, missing} <- [
            url: blank?(Feed.attr(tag, :url)),
            type: blank?(Feed.attr(tag, :type))
          ],
          missing,
          do: "#{label}: #{tag_name(feed, "transcript")} has no #{attribute}."
    end)
  end

  defp chapters(feed) do
    if_any(occurrences(feed, "chapters", :items), fn chapters ->
      for {label, tag} <- chapters,
          {attribute, missing} <- [
            url: blank?(Feed.attr(tag, :url)),
            type: blank?(Feed.attr(tag, :type))
          ],
          missing,
          do: "#{label}: #{tag_name(feed, "chapters")} has no #{attribute}."
    end)
  end

  defp chapters_type(feed) do
    if_any(occurrences(feed, "chapters", :items), fn chapters ->
      for {label, tag} <- chapters,
          type = Feed.attr(tag, :type),
          not blank?(type) and type != @chapters_type,
          do: "#{label}: #{tag_name(feed, "chapters")} type is #{inspect(type)}."
    end)
  end

  defp season(feed), do: number(feed, "season", @integer, "a whole number")
  defp episode(feed), do: number(feed, "episode", @decimal, "a number")

  defp number(feed, local, format, expected) do
    if_any(occurrences(feed, local, :items), fn tags ->
      for {label, tag} <- tags,
          value = Feed.text(tag) || "",
          not (value =~ format),
          do: "#{label}: #{tag_name(feed, local)} is #{inspect(value)}, expected #{expected}."
    end)
  end

  defp soundbite(feed) do
    if_any(occurrences(feed, "soundbite", :items), fn soundbites ->
      for {label, tag} <- soundbites,
          attribute <- [:startTime, :duration],
          value = Feed.attr(tag, attribute) || "",
          not (value =~ @decimal),
          do:
            "#{label}: #{tag_name(feed, "soundbite")} #{attribute} is #{inspect(value)}, " <>
              "expected a number of seconds."
    end)
  end

  defp soundbite_duration(feed) do
    durations =
      for {label, tag} <- occurrences(feed, "soundbite", :items),
          value = Feed.attr(tag, :duration),
          value != nil and value =~ @decimal,
          do: {label, value}

    if_any(durations, fn durations ->
      for {label, value} <- durations,
          {seconds, _} = Float.parse(value),
          seconds < 15 or seconds > 120,
          do: "#{label}: #{tag_name(feed, "soundbite")} lasts #{value} seconds."
    end)
  end

  defp alternate_enclosure(feed) do
    if_any(occurrences(feed, "alternateEnclosure", :items), fn enclosures ->
      for {label, tag} <- enclosures,
          detail <- alternate_enclosure_problems(feed, label, tag),
          do: detail
    end)
  end

  defp alternate_enclosure_problems(feed, label, tag) do
    name = tag_name(feed, "alternateEnclosure")

    sources =
      for source <- tags(tag, feed, "source"), not blank?(Feed.attr(source, :uri)), do: source

    integrities = tags(tag, feed, "integrity")

    integrity_problems =
      for integrity <- integrities,
          detail <- [
            if(Feed.attr(integrity, :type) not in @integrity_types,
              do: "type #{inspect(Feed.attr(integrity, :type))} is not sri or pgp-signature"
            ),
            if(blank?(Feed.attr(integrity, :value)), do: "has no value")
          ],
          detail != nil,
          do: "#{label}: #{tag_name(feed, "integrity")} #{detail}."

    [
      if(blank?(Feed.attr(tag, :type)), do: "#{label}: #{name} has no type."),
      if(sources == [], do: "#{label}: #{name} has no #{tag_name(feed, "source")} with a uri."),
      if(length(integrities) > 1,
        do:
          "#{label}: #{name} has #{length(integrities)} #{tag_name(feed, "integrity")} elements, only one is allowed."
      )
    ]
    |> Enum.reject(&is_nil/1)
    |> Kernel.++(integrity_problems)
  end

  ## Across tags

  defp text_length(feed) do
    texts =
      for {local, where, field, limit} <- @length_limits,
          {label, tag} <- occurrences(feed, local, where),
          text = if(field == :text, do: Feed.text(tag), else: Feed.attr(tag, field)),
          text != nil,
          do: {label, local, field, limit, String.length(text)}

    if_any(texts, fn texts ->
      for {label, local, field, limit, length} <- texts,
          length > limit,
          do:
            "#{label}: #{tag_name(feed, local)} #{if field == :text, do: "text", else: field} " <>
              "is #{length} characters, the limit is #{limit}."
    end)
  end

  defp https(feed) do
    links =
      for {local, where, attribute} <- @link_attributes,
          {label, tag} <- occurrences(feed, local, where),
          url = Feed.attr(tag, attribute),
          not blank?(url),
          do: {label, local, attribute, url}

    if_any(links, fn links ->
      for {label, local, attribute, url} <- links,
          String.downcase(url) |> String.starts_with?("http://"),
          do: "#{label}: #{tag_name(feed, local)} #{attribute} #{inspect(url)} uses http:."
    end)
  end

  defp blank?(value), do: value in [nil, ""]
end
