defmodule CheckMyFeedTest do
  use ExUnit.Case, async: true

  @valid """
  <?xml version="1.0" encoding="UTF-8"?>
  <rss version="2.0">
    <channel>
      <title>Show</title>
      <link>https://example.com</link>
      <description>About the show</description>
      <item>
        <title>Episode 1</title>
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
end
