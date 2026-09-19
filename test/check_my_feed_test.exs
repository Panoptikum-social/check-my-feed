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

  test "a valid feed has no findings and passes every rule" do
    assert {:ok, report} = CheckMyFeed.check(@valid)
    assert report.findings == []
    assert length(report.passed) == length(CheckMyFeed.Rules.all())
  end

  test "a failing rule is not listed as passed" do
    xml = String.replace(@valid, "<link>https://example.com</link>", "")
    {:ok, report} = CheckMyFeed.check(xml)
    refute "rss2.channel.required" in Enum.map(report.passed, & &1.id)
    assert "rss2.root" in Enum.map(report.passed, & &1.id)
  end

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
    assert ids(xml) == ["rss2.item.title_or_description"]
  end

  test "enclosure missing attributes" do
    xml = String.replace(@valid, ~s( length="123" type="audio/mpeg"), "")
    assert ids(xml) == ["rss2.enclosure", "rss2.enclosure"]
  end

  describe "Apple Podcasts rules" do
    defp replace(from, to), do: String.replace(@valid, from, to)

    defp item(n, extra \\ "") do
      """
      <item><title>E#{n}</title><guid>g#{n}</guid>#{extra}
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

      assert ids(replace(~s(<itunes:category text="Technology"/>), three)) == [
               "apple.channel.category"
             ]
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
end
