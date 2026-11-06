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

  use Gettext, backend: CheckMyFeed.Gettext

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
        dgettext(
          "rules",
          "A feed using Podcasting 2.0 tags must declare the namespace on <rss>: " <>
            "xmlns:podcast=\"%{namespace}\". Without it apps may ignore every podcast: tag.",
          namespace: hd(@namespaces)
        ),
        &namespace/1
      ),
      rule(
        "p20.guid.missing",
        :info,
        "tags/guid.md",
        dgettext(
          "rules",
          "<podcast:guid> gives the show an identifier that stays the same when it moves " <>
            "to another host. It's generated once from the feed URL and then kept."
        ),
        &guid_missing/1
      ),
      rule(
        "p20.guid",
        :error,
        "tags/guid.md",
        dgettext(
          "rules",
          "<podcast:guid> must be a UUID version 5 (36 characters with four hyphens)."
        ),
        &guid/1
      ),
      rule(
        "p20.locked.missing",
        :info,
        "tags/locked.md",
        dgettext(
          "rules",
          "<podcast:locked>yes</podcast:locked> tells other hosting platforms not to " <>
            "import the feed, which protects the show against being taken over."
        ),
        &locked_missing/1
      ),
      rule(
        "p20.locked",
        :error,
        "tags/locked.md",
        dgettext(
          "rules",
          "<podcast:locked> must be \"yes\" or \"no\"; " <>
            "its optional owner attribute is an email address."
        ),
        &locked/1
      ),
      rule(
        "p20.single",
        :error,
        "1.0.md",
        dgettext(
          "rules",
          "Some tags may appear only once: guid, locked and medium in the channel; " <>
            "chapters, season and episode in an item; license once per channel or item."
        ),
        &single/1
      ),
      rule(
        "p20.funding",
        :error,
        "tags/funding.md",
        dgettext(
          "rules",
          "<podcast:funding> needs a url and a text that apps show next to the link."
        ),
        &funding/1
      ),
      rule(
        "p20.transcript",
        :error,
        "tags/transcript.md",
        dgettext(
          "rules",
          "<podcast:transcript> needs a url and a type (the transcript's mime type)."
        ),
        &transcript/1
      ),
      rule(
        "p20.chapters",
        :error,
        "tags/chapters.md",
        dgettext(
          "rules",
          "<podcast:chapters> needs a url and a type."
        ),
        &chapters/1
      ),
      rule(
        "p20.chapters.type",
        :info,
        "tags/chapters.md",
        dgettext(
          "rules",
          "The preferred chapters format is JSON, type \"%{type}\".",
          type: @chapters_type
        ),
        &chapters_type/1
      ),
      rule(
        "p20.person",
        :error,
        "tags/person.md",
        dgettext(
          "rules",
          "<podcast:person> needs the person's name or alias as its text."
        ),
        &person/1
      ),
      rule(
        "p20.season",
        :error,
        "tags/season.md",
        dgettext(
          "rules",
          "<podcast:season> must contain the season number as a whole number."
        ),
        &season/1
      ),
      rule(
        "p20.episode",
        :error,
        "tags/episode.md",
        dgettext(
          "rules",
          "<podcast:episode> must contain the episode number, a decimal number such as 12 or 100.5."
        ),
        &episode/1
      ),
      rule(
        "p20.soundbite",
        :error,
        "tags/soundbite.md",
        dgettext(
          "rules",
          "<podcast:soundbite> needs startTime and duration, both in seconds."
        ),
        &soundbite/1
      ),
      rule(
        "p20.soundbite.duration",
        :info,
        "tags/soundbite.md",
        dgettext(
          "rules",
          "A soundbite is recommended to last between 15 and 120 seconds."
        ),
        &soundbite_duration/1
      ),
      rule(
        "p20.location",
        :error,
        "tags/location.md",
        dgettext(
          "rules",
          "<podcast:location> needs a human readable location as its text."
        ),
        &location/1
      ),
      rule(
        "p20.location.attributes",
        :warning,
        "tags/location.md",
        dgettext(
          "rules",
          "<podcast:location> attributes: rel is \"subject\" or \"creator\", geo a geo URI " <>
            "(geo:latitude,longitude), osm an OpenStreetMap id such as R113314, country a " <>
            "two-letter ISO 3166-1 code."
        ),
        &location_attributes/1
      ),
      rule(
        "p20.license",
        :error,
        "tags/license.md",
        dgettext(
          "rules",
          "<podcast:license> needs a license identifier (or a custom license's name) as its text."
        ),
        &license/1
      ),
      rule(
        "p20.medium",
        :error,
        "tags/medium.md",
        dgettext(
          "rules",
          "<podcast:medium> must be one of: %{mediums}.",
          mediums: Enum.join(@mediums ++ @list_mediums, ", ")
        ),
        &medium/1
      ),
      rule(
        "p20.trailer",
        :error,
        "tags/trailer.md",
        dgettext(
          "rules",
          "<podcast:trailer> needs a title as its text, a url and a pubdate in RFC 2822 " <>
            "format; season and length, if given, are numbers."
        ),
        &trailer/1
      ),
      rule(
        "p20.alternate_enclosure",
        :error,
        "tags/alternate-enclosure.md",
        dgettext(
          "rules",
          "<podcast:alternateEnclosure> needs a type and at least one <podcast:source> with a " <>
            "uri; an optional, single <podcast:integrity> has a type (sri or pgp-signature) and a value."
        ),
        &alternate_enclosure/1
      ),
      rule(
        "p20.value",
        :error,
        "tags/value.md",
        dgettext(
          "rules",
          "<podcast:value> needs a type, a method and at least one <podcast:valueRecipient> " <>
            "with type, address and split (a whole number of shares)."
        ),
        &value/1
      ),
      rule(
        "p20.text.length",
        :warning,
        "1.0.md",
        dgettext(
          "rules",
          "Aggregators may cut texts longer than the spec's limits: 128 characters for most " <>
            "texts, 32 for episode display, alternateEnclosure title and rel."
        ),
        &text_length/1
      ),
      rule(
        "p20.https",
        :warning,
        "1.0.md",
        dgettext(
          "rules",
          "The namespace asks for https: links in its tags, not http:."
        ),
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
        do: for(tag <- tags(feed.channel, feed, local), do: {dgettext("rules", "Channel"), tag}),
        else: []

    items =
      if where in [:items, :both],
        do:
          for(
            {item, index} <- Enum.with_index(feed.items, 1),
            tag <- tags(item, feed, local),
            do: {item_label(index), tag}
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
              dgettext(
                "rules",
                "The feed uses podcast: tags but the <rss> element has no xmlns:podcast declaration."
              )
            ]

          other ->
            [
              dgettext("rules", "xmlns:podcast is %{value}, expected %{expected}.",
                value: inspect(other),
                expected: inspect(hd(@namespaces))
              )
            ]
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
      not uses_namespace?(feed) ->
        :not_applicable

      tags(feed.channel, feed, local) == [] ->
        [dgettext("rules", "The channel has no %{tag}.", tag: tag_name(feed, local))]

      true ->
        []
    end
  end

  defp guid(feed) do
    if_any(occurrences(feed, "guid", :channel), fn guids ->
      for {_label, tag} <- guids, detail <- guid_problems(feed, Feed.text(tag)), do: detail
    end)
  end

  defp guid_problems(feed, nil),
    do: [dgettext("rules", "%{tag} is empty.", tag: tag_name(feed, "guid"))]

  defp guid_problems(feed, value) do
    cond do
      not (value =~ @uuid) ->
        [
          dgettext("rules", "%{tag} %{value} is not a UUID.",
            tag: tag_name(feed, "guid"),
            value: inspect(value)
          )
        ]

      String.at(value, 14) != "5" ->
        [
          dgettext("rules", "%{tag} %{value} is not a version 5 UUID.",
            tag: tag_name(feed, "guid"),
            value: inspect(value)
          )
        ]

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
        do:
          dgettext("rules", "%{tag} is %{value}, expected \"yes\" or \"no\".",
            tag: tag_name(feed, "locked"),
            value: inspect(value)
          )
      ),
      if(owner != nil and not (owner =~ @email),
        do:
          dgettext("rules", "%{tag} owner %{owner} is not an email address.",
            tag: tag_name(feed, "locked"),
            owner: inspect(owner)
          )
      )
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp single(feed) do
    parents =
      [{dgettext("rules", "Channel"), feed.channel, @single_in_channel}] ++
        for(
          {item, index} <- Enum.with_index(feed.items, 1),
          do: {item_label(index), item, @single_in_item}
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
          do:
            dgettext("rules", "%{label} has %{count} %{tag} elements, only one is allowed.",
              label: label,
              count: count,
              tag: tag_name(feed, local)
            )
    end)
  end

  defp medium(feed) do
    if_any(occurrences(feed, "medium", :channel), fn mediums ->
      for {_label, tag} <- mediums,
          value = Feed.text(tag) || "",
          value not in (@mediums ++ @list_mediums),
          do:
            dgettext("rules", "%{tag} is %{value}, which isn't a known medium.",
              tag: tag_name(feed, "medium"),
              value: inspect(value)
            )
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
      if(Feed.text(tag) == nil,
        do: dgettext("rules", "%{label}: %{tag} has no title.", label: label, tag: name)
      ),
      if(blank?(Feed.attr(tag, :url)),
        do: dgettext("rules", "%{label}: %{tag} has no url.", label: label, tag: name)
      ),
      cond do
        blank?(pubdate) ->
          dgettext("rules", "%{label}: %{tag} has no pubdate.", label: label, tag: name)

        not (pubdate =~ @rfc2822_date) ->
          dgettext("rules", "%{label}: %{tag} pubdate %{value} is not in RFC 2822 format.",
            label: label,
            tag: name,
            value: inspect(pubdate)
          )

        true ->
          nil
      end,
      if(season != nil and not (season =~ @integer),
        do:
          dgettext("rules", "%{label}: %{tag} season %{value} is not a whole number.",
            label: label,
            tag: name,
            value: inspect(season)
          )
      ),
      if(length != nil and not (length =~ @integer),
        do:
          dgettext("rules", "%{label}: %{tag} length %{value} is not a number of bytes.",
            label: label,
            tag: name,
            value: inspect(length)
          )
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
              do:
                dgettext("rules", "%{label}: %{tag} has no url.",
                  label: label,
                  tag: tag_name(feed, "funding")
                )
            ),
            if(Feed.text(tag) == nil,
              do:
                dgettext("rules", "%{label}: %{tag} has no text to show next to the link.",
                  label: label,
                  tag: tag_name(feed, "funding")
                )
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
          do:
            dgettext("rules", "%{label}: %{tag} has no name.",
              label: label,
              tag: tag_name(feed, "person")
            )
    end)
  end

  defp location(feed) do
    if_any(occurrences(feed, "location", :both), fn locations ->
      for {label, tag} <- locations,
          Feed.text(tag) == nil,
          do:
            dgettext("rules", "%{label}: %{tag} has no text.",
              label: label,
              tag: tag_name(feed, "location")
            )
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
            dgettext("rules", "%{label}: %{tag} %{attribute} %{value} is not valid.",
              label: label,
              tag: tag_name(feed, "location"),
              attribute: attribute,
              value: inspect(value)
            )
    end)
  end

  defp license(feed) do
    if_any(occurrences(feed, "license", :both), fn licenses ->
      for {label, tag} <- licenses,
          Feed.text(tag) == nil,
          do:
            dgettext("rules", "%{label}: %{tag} has no license identifier.",
              label: label,
              tag: tag_name(feed, "license")
            )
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
        if(blank?(Feed.attr(tag, :type)),
          do: dgettext("rules", "%{label}: %{tag} has no type.", label: label, tag: name)
        ),
        if(blank?(Feed.attr(tag, :method)),
          do: dgettext("rules", "%{label}: %{tag} has no method.", label: label, tag: name)
        ),
        if(recipients == [],
          do:
            dgettext("rules", "%{label}: %{tag} has no %{recipient}.",
              label: label,
              tag: name,
              recipient: tag_name(feed, "valueRecipient")
            )
        )
      ]

    recipient_problems =
      for {recipient, index} <- Enum.with_index(recipients, 1),
          binds = [label: label, tag: tag_name(feed, "valueRecipient"), index: index],
          detail <- [
            if(blank?(Feed.attr(recipient, :type)),
              do: dgettext("rules", "%{label}: %{tag} %{index} has no type.", binds)
            ),
            if(blank?(Feed.attr(recipient, :address)),
              do: dgettext("rules", "%{label}: %{tag} %{index} has no address.", binds)
            ),
            if(not ((Feed.attr(recipient, :split) || "") =~ @integer),
              do:
                dgettext(
                  "rules",
                  "%{label}: %{tag} %{index} split %{value} is not a whole number.",
                  [value: inspect(Feed.attr(recipient, :split))] ++ binds
                )
            )
          ],
          detail != nil,
          do: detail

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
          do:
            dgettext("rules", "%{label}: %{tag} has no %{attribute}.",
              label: label,
              tag: tag_name(feed, "transcript"),
              attribute: attribute
            )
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
          do:
            dgettext("rules", "%{label}: %{tag} has no %{attribute}.",
              label: label,
              tag: tag_name(feed, "chapters"),
              attribute: attribute
            )
    end)
  end

  defp chapters_type(feed) do
    if_any(occurrences(feed, "chapters", :items), fn chapters ->
      for {label, tag} <- chapters,
          type = Feed.attr(tag, :type),
          not blank?(type) and type != @chapters_type,
          do:
            dgettext("rules", "%{label}: %{tag} type is %{type}.",
              label: label,
              tag: tag_name(feed, "chapters"),
              type: inspect(type)
            )
    end)
  end

  defp season(feed), do: number(feed, "season", @integer)
  defp episode(feed), do: number(feed, "episode", @decimal)

  defp number(feed, local, format) do
    if_any(occurrences(feed, local, :items), fn tags ->
      for {label, tag} <- tags,
          value = Feed.text(tag) || "",
          not (value =~ format),
          do:
            number_problem(local, label: label, tag: tag_name(feed, local), value: inspect(value))
    end)
  end

  defp number_problem("season", binds),
    do: dgettext("rules", "%{label}: %{tag} is %{value}, expected a whole number.", binds)

  defp number_problem(_episode, binds),
    do: dgettext("rules", "%{label}: %{tag} is %{value}, expected a number.", binds)

  defp soundbite(feed) do
    if_any(occurrences(feed, "soundbite", :items), fn soundbites ->
      for {label, tag} <- soundbites,
          attribute <- [:startTime, :duration],
          value = Feed.attr(tag, attribute) || "",
          not (value =~ @decimal),
          do:
            dgettext(
              "rules",
              "%{label}: %{tag} %{attribute} is %{value}, expected a number of seconds.",
              label: label,
              tag: tag_name(feed, "soundbite"),
              attribute: attribute,
              value: inspect(value)
            )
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
          do:
            dgettext("rules", "%{label}: %{tag} lasts %{value} seconds.",
              label: label,
              tag: tag_name(feed, "soundbite"),
              value: value
            )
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
          binds = [label: label, tag: tag_name(feed, "integrity")],
          detail <- [
            if(Feed.attr(integrity, :type) not in @integrity_types,
              do:
                dgettext(
                  "rules",
                  "%{label}: %{tag} type %{type} is not sri or pgp-signature.",
                  [type: inspect(Feed.attr(integrity, :type))] ++ binds
                )
            ),
            if(blank?(Feed.attr(integrity, :value)),
              do: dgettext("rules", "%{label}: %{tag} has no value.", binds)
            )
          ],
          detail != nil,
          do: detail

    [
      if(blank?(Feed.attr(tag, :type)),
        do: dgettext("rules", "%{label}: %{tag} has no type.", label: label, tag: name)
      ),
      if(sources == [],
        do:
          dgettext("rules", "%{label}: %{tag} has no %{source} with a uri.",
            label: label,
            tag: name,
            source: tag_name(feed, "source")
          )
      ),
      if(length(integrities) > 1,
        do:
          dgettext(
            "rules",
            "%{label}: %{tag} has %{count} %{integrity} elements, only one is allowed.",
            label: label,
            tag: name,
            count: length(integrities),
            integrity: tag_name(feed, "integrity")
          )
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
            length_problem(field,
              label: label,
              tag: tag_name(feed, local),
              field: field,
              length: length,
              limit: limit
            )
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
          do:
            dgettext("rules", "%{label}: %{tag} %{attribute} %{url} uses http:.",
              label: label,
              tag: tag_name(feed, local),
              attribute: attribute,
              url: inspect(url)
            )
    end)
  end

  defp length_problem(:text, binds),
    do:
      dgettext(
        "rules",
        "%{label}: %{tag} text is %{length} characters, the limit is %{limit}.",
        binds
      )

  defp length_problem(_attribute, binds),
    do:
      dgettext(
        "rules",
        "%{label}: %{tag} %{field} is %{length} characters, the limit is %{limit}.",
        binds
      )

  defp item_label(index), do: dgettext("rules", "Item %{index}", index: index)

  defp blank?(value), do: value in [nil, ""]
end
