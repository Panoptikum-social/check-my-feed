defmodule CheckMyFeedTest do
  use ExUnit.Case, async: true

  @valid """
  <?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
    <channel>
      <title>Show</title>
      <link>https://example.com</link>
      <description>About the show</description>
      <language>en</language>
      <itunes:explicit>false</itunes:explicit>
      <itunes:image href="https://example.com/cover.jpg"/>
      <itunes:category text="Technology"/>
      <item>
        <title>Episode 1</title>
        <guid>ep-1</guid>
        <pubDate>Sat, 01 Apr 2023 19:00:00 GMT</pubDate>
        <itunes:episode>1</itunes:episode>
        <enclosure url="https://example.com/1.mp3" length="123" type="audio/mpeg"/>
      </item>
    </channel>
  </rss>
  """

  defp ids(xml) do
    {:ok, report} = CheckMyFeed.check(xml)
    Enum.map(report.findings, & &1.rule_id)
  end

  defp rule_ids(rules), do: Enum.map(rules, & &1.id)

  test "a valid feed has no findings, every rule passes or has nothing to check" do
    assert {:ok, report} = CheckMyFeed.check(@valid)
    assert report.findings == []

    assert Enum.sort(rule_ids(report.passed) ++ rule_ids(report.not_applicable)) ==
             Enum.sort(rule_ids(CheckMyFeed.Rules.all()))

    assert "rss2.root" in rule_ids(report.passed)
    # no <itunes:type> in the feed
    assert "apple.channel.type" in rule_ids(report.not_applicable)
  end

  test "an optional tag that is there makes its rule applicable" do
    xml = String.replace(@valid, "<language>", "<itunes:type>episodic</itunes:type><language>")
    {:ok, report} = CheckMyFeed.check(xml)
    assert "apple.channel.type" in rule_ids(report.passed)
    refute "apple.channel.type" in rule_ids(report.not_applicable)
  end

  test "episode and enclosure rules have nothing to check in a feed without episodes" do
    xml = Regex.replace(~r/<item>.*<\/item>/s, @valid, "")
    {:ok, report} = CheckMyFeed.check(xml)

    assert Enum.map(report.findings, & &1.rule_id) == ["apple.channel.episodes"]

    for id <-
          ["rss2.enclosure", "rss2.item.title_or_description", "apple.item.title"] ++
            ["apple.item.guid", "apple.enclosure.length", "apple.item.numbering.consistency"] do
      assert id in rule_ids(report.not_applicable)
      refute id in rule_ids(report.passed)
    end
  end

  test "channel rules have nothing to check without a channel" do
    {:ok, report} = CheckMyFeed.check(~s(<rss version="2.0"></rss>))
    assert Enum.map(report.findings, & &1.rule_id) == ["rss2.channel"]
    assert "rss2.channel.required" in rule_ids(report.not_applicable)
    assert "apple.channel.image" in rule_ids(report.not_applicable)
  end

  test "a failing rule is not listed as passed" do
    xml = String.replace(@valid, "<link>https://example.com</link>", "")
    {:ok, report} = CheckMyFeed.check(xml)
    refute "rss2.channel.required" in Enum.map(report.passed, & &1.id)
    assert "rss2.root" in Enum.map(report.passed, & &1.id)
  end

  # xmerl logs the fatal parse error itself before exiting (Quinn gives no
  # way to pass its :quiet option), so keep that line out of the test output
  @tag :capture_log
  test "unparseable XML is an error, not a crash" do
    assert {:error, {:invalid_xml, _}} = CheckMyFeed.check("<rss><channel></rss>")
  end

  test "wrong root element" do
    assert "rss2.root" in ids("<feed><title>x</title></feed>")
  end

  test "wrong rss version" do
    xml = String.replace(@valid, ~s(version="2.0"), ~s(version="0.91"))
    assert ids(xml) == ["rss2.root"]
  end

  test "missing channel" do
    assert ids(~s(<rss version="2.0"></rss>)) == ["rss2.channel"]
  end

  test "missing channel elements are reported one by one" do
    xml = String.replace(@valid, "<link>https://example.com</link>", "")
    {:ok, %{findings: [finding]}} = CheckMyFeed.check(xml)
    assert finding.rule_id == "rss2.channel.required"
    assert finding.detail =~ "<link>"
    assert finding.severity == :error
    assert finding.spec_url =~ "rssboard.org"
    assert finding.description != ""
  end

  test "item without title and description" do
    xml = String.replace(@valid, "<title>Episode 1</title>", "")
    assert ids(xml) == ["rss2.item.title_or_description", "apple.item.title"]
  end

  test "enclosure missing attributes" do
    xml = String.replace(@valid, ~s( length="123" type="audio/mpeg"), "")
    assert ids(xml) == ["rss2.enclosure", "rss2.enclosure"]
  end

  describe "Apple Podcasts rules" do
    defp replace(from, to), do: String.replace(@valid, from, to)

    defp item(n, extra \\ "") do
      """
      <item><title>E#{n}</title><guid>g#{n}</guid><pubDate>Sat, 01 Apr 2023 19:00:00 GMT</pubDate>#{extra}
      <enclosure url="https://example.com/#{n}.mp3" length="1" type="audio/mpeg"/></item>
      """
    end

    defp replace_items(items), do: Regex.replace(~r/<item>.*<\/item>/s, @valid, items)

    test "missing artwork" do
      assert ids(replace(~s(<itunes:image href="https://example.com/cover.jpg"/>), "")) ==
               ["apple.channel.image"]
    end

    test "artwork with a wrong extension" do
      assert ids(replace("cover.jpg", "cover.gif")) == ["apple.channel.image.format"]
    end

    test "artwork without an extension is not judged" do
      assert ids(replace("cover.jpg", "cover")) == []
    end

    test "missing or wrong itunes namespace" do
      xml =
        String.replace(@valid, ~s( xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"), "")

      assert "apple.namespace" in ids(xml)

      wrong = replace("podcast-1.0.dtd", "Podcast-1.0.dtd")
      assert ids(wrong) == ["apple.namespace"]
    end

    test "artwork of an episode with a wrong extension" do
      xml = replace_items(item(1, ~s(<itunes:image href="https://example.com/ep.gif"/>)))
      {:ok, %{findings: [finding]}} = CheckMyFeed.check(xml)
      assert finding.rule_id == "apple.channel.image.format"
      assert finding.detail =~ "Item 1 artwork"
    end

    test "language must look like an ISO 639 code" do
      assert ids(replace("<language>en</language>", "<language>de-AT</language>")) == []

      assert ids(replace("<language>en</language>", "<language>english</language>")) ==
               ["apple.channel.language"]
    end

    test "missing language and explicit" do
      xml =
        replace("<language>en</language>", "")
        |> String.replace("<itunes:explicit>false</itunes:explicit>", "")

      assert ids(xml) == ["apple.channel.language", "apple.channel.explicit"]
    end

    test "explicit with a legacy value" do
      assert ids(replace(">false<", ">no<")) == ["apple.channel.explicit"]
      assert ids(replace(">false<", ">False<")) == []
    end

    test "no category, too many categories" do
      assert ids(replace(~s(<itunes:category text="Technology"/>), "")) == [
               "apple.channel.category"
             ]

      three =
        ~s(<itunes:category text="Technology"/><itunes:category text="History"/><itunes:category text="Government"/>)

      {:ok, %{findings: [finding]}} =
        CheckMyFeed.check(replace(~s(<itunes:category text="Technology"/>), three))

      assert finding.rule_id == "apple.channel.category.count"
      assert finding.severity == :info
    end

    test "required Apple tags are errors, not warnings" do
      xml =
        replace("<language>en</language>", "")
        |> String.replace("<itunes:explicit>false</itunes:explicit>", "")

      {:ok, report} = CheckMyFeed.check(xml)
      assert Enum.all?(report.findings, &(&1.severity == :error))
    end

    test "show type" do
      assert ids(replace("<language>", "<itunes:type>serial</itunes:type><language>")) == []

      assert ids(replace("<language>", "<itunes:type>random</itunes:type><language>")) ==
               ["apple.channel.type"]
    end

    test "serial shows need episode numbers on full episodes" do
      serial = replace("<language>", "<itunes:type>serial</itunes:type><language>")

      xml =
        Regex.replace(
          ~r/<item>.*<\/item>/s,
          serial,
          item(1, "<itunes:episode>1</itunes:episode>") <> item(2)
        )

      assert ids(xml) == ["apple.item.numbering.serial", "apple.item.numbering.consistency"]

      trailer = item(2, "<itunes:episodeType>trailer</itunes:episodeType>")

      xml =
        Regex.replace(
          ~r/<item>.*<\/item>/s,
          serial,
          item(1, "<itunes:episode>1</itunes:episode>") <> trailer
        )

      assert ids(xml) == []
    end

    test "description length" do
      long = String.duplicate("a", 4001)
      assert ids(replace("About the show", long)) == ["apple.description.length"]

      assert ids(replace("About the show", String.duplicate("ä", 2001))) == [
               "apple.description.length"
             ]

      episode = item(1, "<description>#{String.duplicate("a", 10_001)}</description>")
      assert ids(replace_items(episode)) == ["apple.description.length"]
    end

    test "short text values are limited to 255 characters" do
      assert ids(replace("<title>Show</title>", "<title>#{String.duplicate("a", 256)}</title>")) ==
               ["apple.short_text.length"]
    end

    test "block and complete only work with Yes" do
      assert ids(replace("<language>", "<itunes:block>Yes</itunes:block><language>")) == []

      assert ids(replace("<language>", "<itunes:complete>true</itunes:complete><language>")) ==
               ["apple.block_complete"]
    end

    test "episode title, pubDate and explicit" do
      assert ids(replace("<title>Episode 1</title>", "<description>x</description>")) == [
               "apple.item.title"
             ]

      assert ids(replace("<pubDate>Sat, 01 Apr 2023 19:00:00 GMT</pubDate>", "")) == [
               "apple.item.pubdate"
             ]

      assert ids(replace("Sat, 01 Apr 2023 19:00:00 GMT", "2023-04-01")) == ["apple.item.pubdate"]

      assert ids(replace_items(item(1, "<itunes:explicit>maybe</itunes:explicit>"))) == [
               "apple.item.explicit"
             ]
    end

    test "podcast:transcript needs url and a supported type" do
      # only Apple's view of the tag here, the namespace isn't declared in @valid
      apple_ids = fn xml -> Enum.filter(ids(xml), &String.starts_with?(&1, "apple.")) end

      ok = ~s(<podcast:transcript url="https://example.com/t.vtt" type="text/vtt"/>)
      assert apple_ids.(replace_items(item(1, ok))) == []

      bad = ~s(<podcast:transcript url="https://example.com/t.txt" type="text/plain"/>)
      assert apple_ids.(replace_items(item(1, bad))) == ["apple.item.transcript"]
    end

    test "unknown category and wrong subcategory" do
      assert ids(replace("Technology", "Gadgets")) == ["apple.channel.category.taxonomy"]

      nested =
        ~s(<itunes:category text="Business"><itunes:category text="Stand-Up"/></itunes:category>)

      {:ok, %{findings: [finding]}} =
        CheckMyFeed.check(replace(~s(<itunes:category text="Technology"/>), nested))

      assert finding.detail =~ "not a subcategory"

      ok =
        ~s(<itunes:category text="Business"><itunes:category text="Careers"/></itunes:category>)

      assert ids(replace(~s(<itunes:category text="Technology"/>), ok)) == []
    end

    test "category names with ampersands are decoded" do
      cat = ~s(<itunes:category text="Health &amp; Fitness"/>)
      assert ids(replace(~s(<itunes:category text="Technology"/>), cat)) == []
    end

    test "no episodes" do
      assert ids(replace_items("")) == ["apple.channel.episodes"]
    end

    test "missing and duplicate guids" do
      assert ids(replace("<guid>ep-1</guid>", "")) == ["apple.item.guid"]

      {:ok, %{findings: [finding]}} = CheckMyFeed.check(replace_items(item(1) <> item(1)))
      assert finding.rule_id == "apple.item.guid.unique" and finding.detail =~ "items 1, 2"
    end

    test "missing and multiple enclosures" do
      no_enclosure = Regex.replace(~r/<enclosure[^>]*\/>/, @valid, "")
      assert ids(no_enclosure) == ["apple.item.enclosure"]

      two =
        replace(
          "</item>",
          ~s(<enclosure url="https://example.com/2.mp3" length="1" type="audio/mpeg"/></item>)
        )

      assert ids(two) == ["apple.item.enclosure"]
    end

    test "enclosure length, url and type" do
      assert ids(replace(~s(length="123"), ~s(length="12kb"))) == ["apple.enclosure.length"]

      assert ids(replace("https://example.com/1.mp3", "ftp://example.com/1.mp3")) == [
               "apple.enclosure.url"
             ]

      assert ids(replace("https://example.com/1.mp3", "https://example.com/über.mp3")) == [
               "apple.enclosure.url"
             ]

      assert ids(replace("audio/mpeg", "mp3")) == ["apple.enclosure.type.format"]
      assert ids(replace("audio/mpeg", "audio/ogg")) == ["apple.enclosure.type.supported"]
      assert ids(replace("audio/mpeg", "audio/mp3")) == ["apple.enclosure.type.supported"]
    end

    test "ADTS AAC is tolerated with a hint" do
      xml =
        replace("https://example.com/1.mp3", "https://example.com/1.aac")
        |> String.replace("audio/mpeg", "audio/aac")

      {:ok, %{findings: [finding]}} = CheckMyFeed.check(xml)
      assert finding.rule_id == "apple.enclosure.adts"
      assert finding.severity == :info
    end

    test "enclosure url needs a supported file extension" do
      assert ids(replace("https://example.com/1.mp3", "https://example.com/1.mp3?token=x")) == []

      assert ids(replace("https://example.com/1.mp3", "https://example.com/1.ogg")) == [
               "apple.enclosure.extension"
             ]

      assert ids(replace("https://example.com/1.mp3", "https://example.com/stream")) == [
               "apple.enclosure.extension"
             ]
    end

    test "episode type and numbering values" do
      assert ids(replace_items(item(1, "<itunes:episodeType>special</itunes:episodeType>"))) == [
               "apple.item.episode_type"
             ]

      assert ids(replace_items(item(1, "<itunes:episode>one</itunes:episode>"))) == [
               "apple.item.numbering"
             ]

      assert ids(replace_items(item(1, "<itunes:season>0</itunes:season>"))) == [
               "apple.item.numbering"
             ]
    end

    test "duplicate numbers among full episodes, but not for bonus episodes" do
      full = ~s(<itunes:season>1</itunes:season><itunes:episode>1</itunes:episode>)

      assert ids(replace_items(item(1, full) <> item(2, full))) == [
               "apple.item.numbering.duplicates"
             ]

      bonus = full <> "<itunes:episodeType>bonus</itunes:episodeType>"
      assert ids(replace_items(item(1, full) <> item(2, bonus))) == []
    end

    test "some episodes numbered, others not" do
      xml = replace_items(item(1, "<itunes:episode>1</itunes:episode>") <> item(2))
      {:ok, %{findings: [finding]}} = CheckMyFeed.check(xml)
      assert finding.rule_id == "apple.item.numbering.consistency"
      assert finding.severity == :info
    end
  end

  describe "locale" do
    @no_title_no_description """
    <rss version="2.0"><channel><title>T</title><link>https://example.com</link>
    <description>D</description><item><guid>1</guid></item></channel></rss>
    """

    test "descriptions and details come in the chosen language" do
      assert {:ok, report} = CheckMyFeed.check(@no_title_no_description, locale: "de")
      finding = Enum.find(report.findings, &(&1.rule_id == "rss2.item.title_or_description"))
      assert finding.detail == "Episode 1 hat weder <title> noch <description>."
      assert finding.description =~ "Jedes <item> braucht"
    end

    test "English by default and for unknown locales" do
      for opts <- [[], [locale: "xx"]] do
        assert {:ok, report} = CheckMyFeed.check(@no_title_no_description, opts)
        finding = Enum.find(report.findings, &(&1.rule_id == "rss2.item.title_or_description"))
        assert finding.detail == "Item 1 has neither <title> nor <description>."
      end
    end

    test "the caller's locale stays as it was" do
      Gettext.put_locale(CheckMyFeed.Gettext, "en")
      CheckMyFeed.check(@no_title_no_description, locale: "de")
      assert Gettext.get_locale(CheckMyFeed.Gettext) == "en"
    end

    test "standard names" do
      assert CheckMyFeed.standard_name(:apple, locale: "de") == "Apple Podcasts"
      assert CheckMyFeed.standard_name(:something) == "something"
    end
  end
end
