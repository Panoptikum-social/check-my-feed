defmodule CheckMyFeed.Podcasting20Test do
  use ExUnit.Case, async: true

  @valid """
  <?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"
       xmlns:podcast="https://podcastindex.org/namespace/1.0">
    <channel>
      <title>Show</title>
      <link>https://example.com</link>
      <description>About the show</description>
      <language>en</language>
      <itunes:explicit>false</itunes:explicit>
      <itunes:image href="https://example.com/cover.jpg"/>
      <itunes:category text="Technology"/>
      <podcast:guid>9b024349-ccf0-5f69-a609-6b82873eab3c</podcast:guid>
      <podcast:locked owner="host@example.com">yes</podcast:locked>
      <podcast:medium>podcast</podcast:medium>
      <podcast:funding url="https://example.com/support">Support the show</podcast:funding>
      <podcast:person role="host" img="https://example.com/jane.jpg">Jane Doe</podcast:person>
      <podcast:location rel="creator" geo="geo:30.2672,97.7431" osm="R113314" country="US">Austin, TX</podcast:location>
      <podcast:license url="https://creativecommons.org/licenses/by/4.0/">cc-by-4.0</podcast:license>
      <podcast:trailer url="https://example.com/trailer.mp3" pubdate="Thu, 01 Apr 2021 08:00:00 EST" length="1" type="audio/mpeg" season="1">Trailer</podcast:trailer>
      <podcast:value type="lightning" method="keysend" suggested="0.00000005000">
        <podcast:valueRecipient name="Jane" type="node" address="02d5c1bf8b940dc9cadca86d1b0a3c37fbe39cee4c7e839e33bef9174531d27f52" split="100"/>
      </podcast:value>
      <item>
        <title>Episode 1</title>
        <guid>ep-1</guid>
        <pubDate>Sat, 01 Apr 2023 19:00:00 GMT</pubDate>
        <itunes:episode>1</itunes:episode>
        <enclosure url="https://example.com/1.mp3" length="123" type="audio/mpeg"/>
        <podcast:season name="First">1</podcast:season>
        <podcast:episode display="One">1</podcast:episode>
        <podcast:transcript url="https://example.com/1.vtt" type="text/vtt"/>
        <podcast:chapters url="https://example.com/1.json" type="application/json+chapters"/>
        <podcast:soundbite startTime="73.0" duration="60.0">Highlight</podcast:soundbite>
        <podcast:alternateEnclosure type="audio/opus" length="1" title="Opus">
          <podcast:source uri="https://example.com/1.opus"/>
          <podcast:integrity type="sri" value="sha384-ExVqijgYHm15PqQqdXfW95x+Rs6C+d6E/ICxyQOeFevnxNLR/wtJNrNYTjIysUBo"/>
        </podcast:alternateEnclosure>
      </item>
    </channel>
  </rss>
  """

  defp p20_ids(xml) do
    {:ok, report} = CheckMyFeed.check(xml)

    report.findings
    |> Enum.filter(&(&1.standard == :podcasting20))
    |> Enum.map(& &1.rule_id)
  end

  defp replace(old, new) do
    assert String.contains?(@valid, old), "fixture doesn't contain #{inspect(old)}"
    String.replace(@valid, old, new)
  end

  defp details(xml, rule_id) do
    {:ok, report} = CheckMyFeed.check(xml)
    for finding <- report.findings, finding.rule_id == rule_id, do: finding.detail
  end

  test "a feed using every core tag correctly has no findings at all" do
    assert {:ok, report} = CheckMyFeed.check(@valid)
    assert report.findings == []

    passed = for rule <- report.passed, rule.standard == :podcasting20, do: rule.id
    assert "p20.value" in passed
    assert "p20.alternate_enclosure" in passed
  end

  test "a feed without the namespace gets no Podcasting 2.0 findings" do
    xml = """
    <rss version="2.0"><channel><title>Show</title><link>https://example.com</link>
    <description>d</description><item><title>E</title></item></channel></rss>
    """

    assert p20_ids(xml) == []
  end

  test "the standard's display name comes from the library" do
    assert CheckMyFeed.standard_name(:podcasting20) == "Podcasting 2.0"
    assert CheckMyFeed.standard_name(:apple) == "Apple Podcasts"
    assert CheckMyFeed.standard_name(:rss2) == "RSS 2.0"
  end

  describe "namespace and prefix" do
    test "podcast: tags without the declaration" do
      xml = replace(~s(\n     xmlns:podcast="https://podcastindex.org/namespace/1.0"), "")
      assert "p20.namespace" in p20_ids(xml)
    end

    test "a wrong namespace URL" do
      xml =
        replace("https://podcastindex.org/namespace/1.0", "http://podcastindex.org/namespace/1.0")

      assert "p20.namespace" in p20_ids(xml)
    end

    test "the GitHub alias of the namespace URL is accepted" do
      xml =
        replace(
          "https://podcastindex.org/namespace/1.0",
          "https://github.com/Podcastindex-org/podcast-namespace/blob/main/docs/1.0.md"
        )

      assert p20_ids(xml) == []
    end

    test "another prefix is followed" do
      xml =
        @valid
        |> String.replace("xmlns:podcast=", "xmlns:p20=")
        |> String.replace("<podcast:", "<p20:")
        |> String.replace("</podcast:", "</p20:")

      assert p20_ids(xml) == []

      assert p20_ids(String.replace(xml, "<p20:medium>podcast", "<p20:medium>radio")) == [
               "p20.medium"
             ]
    end
  end

  describe "channel" do
    test "missing guid and locked are hints" do
      xml =
        @valid
        |> String.replace(~r/\s*<podcast:guid>.*<\/podcast:guid>/, "")
        |> String.replace(~r/\s*<podcast:locked.*<\/podcast:locked>/, "")

      assert p20_ids(xml) == ["p20.guid.missing", "p20.locked.missing"]
    end

    test "guid must be a version 5 UUID" do
      assert p20_ids(replace("9b024349-ccf0-5f69", "not-a-uuid")) == ["p20.guid"]

      [detail] = details(replace("9b024349-ccf0-5f69", "9b024349-ccf0-4f69"), "p20.guid")
      assert detail =~ "not a version 5 UUID"
    end

    test "locked must be yes or no, owner an email" do
      assert p20_ids(replace(">yes</podcast:locked>", ">true</podcast:locked>")) == ["p20.locked"]
      assert p20_ids(replace("host@example.com", "host")) == ["p20.locked"]
    end

    test "single tags" do
      xml =
        replace(
          "<podcast:medium>podcast</podcast:medium>",
          String.duplicate("<podcast:medium>podcast</podcast:medium>", 2)
        )

      [detail] = details(xml, "p20.single")
      assert detail =~ "Channel has 2"
    end

    test "unknown medium, list mediums are known" do
      assert p20_ids(replace("<podcast:medium>podcast", "<podcast:medium>radio")) == [
               "p20.medium"
             ]

      assert p20_ids(replace("<podcast:medium>podcast", "<podcast:medium>musicL")) == []
    end

    test "trailer needs title, url and an RFC 2822 pubdate" do
      assert p20_ids(
               replace(~s(pubdate="Thu, 01 Apr 2021 08:00:00 EST"), ~s(pubdate="2021-04-01"))
             ) == [
               "p20.trailer"
             ]

      assert p20_ids(replace(">Trailer</podcast:trailer>", "></podcast:trailer>")) == [
               "p20.trailer"
             ]

      assert p20_ids(replace(~s(season="1"), ~s(season="one"))) == ["p20.trailer"]
    end
  end

  describe "channel or items" do
    test "funding needs url and text" do
      assert p20_ids(replace(~s(url="https://example.com/support"), "")) == ["p20.funding"]
      assert p20_ids(replace(">Support the show<", "><")) == ["p20.funding"]
    end

    test "person needs a name" do
      assert p20_ids(replace(">Jane Doe<", "><")) == ["p20.person"]
    end

    test "location needs text, attributes in their formats" do
      assert p20_ids(replace(">Austin, TX<", "><")) == ["p20.location"]
      assert p20_ids(replace(~s(country="US"), ~s(country="USA"))) == ["p20.location.attributes"]

      assert p20_ids(replace(~s(geo="geo:30.2672,97.7431"), ~s(geo="30.2672,97.7431"))) == [
               "p20.location.attributes"
             ]

      assert p20_ids(replace(~s(rel="creator"), ~s(rel="maker"))) == ["p20.location.attributes"]
    end

    test "license needs an identifier" do
      assert p20_ids(replace(">cc-by-4.0<", "><")) == ["p20.license"]
    end

    test "value needs type, method and recipients with a whole-number split" do
      assert p20_ids(replace(~s(method="keysend"), "")) == ["p20.value"]
      assert p20_ids(replace(~s(split="100"), ~s(split="50%"))) == ["p20.value"]

      xml = Regex.replace(~r/\s*<podcast:valueRecipient[^>]*\/>/, @valid, "")
      [detail] = details(xml, "p20.value")
      assert detail =~ "has no <podcast:valueRecipient>"
    end
  end

  describe "items" do
    test "transcript needs url and type" do
      assert p20_ids(replace(~s( type="text/vtt"), "")) == ["p20.transcript"]
    end

    test "chapters need url and type, JSON is preferred" do
      assert p20_ids(replace(~s(url="https://example.com/1.json" ), "")) == ["p20.chapters"]
      assert p20_ids(replace("application/json+chapters", "text/plain")) == ["p20.chapters.type"]
    end

    test "season is a whole number, episode a decimal" do
      assert p20_ids(replace(">1</podcast:season>", ">first</podcast:season>")) == ["p20.season"]
      assert p20_ids(replace(">1</podcast:season>", "></podcast:season>")) == ["p20.season"]
      assert p20_ids(replace(">1</podcast:episode>", ">100.5</podcast:episode>")) == []
      assert p20_ids(replace(">1</podcast:episode>", ">#1</podcast:episode>")) == ["p20.episode"]
    end

    test "soundbite needs numeric startTime and duration, 15 to 120 seconds recommended" do
      assert p20_ids(replace(~s(startTime="73.0" ), "")) == ["p20.soundbite"]
      assert p20_ids(replace(~s(duration="60.0"), ~s(duration="1:00"))) == ["p20.soundbite"]
      assert p20_ids(replace(~s(duration="60.0"), ~s(duration="5"))) == ["p20.soundbite.duration"]
    end

    test "alternate enclosure needs type and a source, integrity in its format" do
      assert p20_ids(replace(~s(type="audio/opus" ), "")) == ["p20.alternate_enclosure"]

      assert p20_ids(replace(~s(<podcast:source uri="https://example.com/1.opus"/>), "")) == [
               "p20.alternate_enclosure"
             ]

      assert p20_ids(replace(~s(type="sri"), ~s(type="md5"))) == ["p20.alternate_enclosure"]
    end
  end

  describe "across tags" do
    test "text length limits" do
      long = String.duplicate("x", 129)
      [detail] = details(replace(">Jane Doe<", ">#{long}<"), "p20.text.length")
      assert detail =~ "129 characters, the limit is 128"

      assert p20_ids(replace(~s(display="One"), ~s(display="#{String.duplicate("x", 33)}"))) == [
               "p20.text.length"
             ]
    end

    test "http: links" do
      [detail] =
        details(replace("https://example.com/support", "http://example.com/support"), "p20.https")

      assert detail =~ "<podcast:funding> url"
    end
  end
end
