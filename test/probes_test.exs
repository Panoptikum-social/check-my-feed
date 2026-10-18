defmodule CheckMyFeed.ProbesTest do
  use ExUnit.Case, async: true

  @good_image %{
    format: "JPEG",
    width: 1400,
    height: 1400,
    colorspace: "sRGB",
    alpha: false,
    dpi: 72.0
  }

  defp artwork(url \\ "https://example.com/cover.jpg", result),
    do: %{artwork: [%{label: "Artwork", url: url, result: result}]}

  defp enclosure(result, feed_length \\ "123", feed_type \\ "audio/mpeg") do
    %{
      enclosures: [
        %{
          label: "Item 1",
          url: "https://example.com/1.mp3",
          feed_length: feed_length,
          feed_type: feed_type,
          result: result
        }
      ]
    }
  end

  defp ids(probes) do
    {:ok, report} = CheckMyFeed.check_probes(probes)
    Enum.map(report.findings, & &1.rule_id)
  end

  defp details(probes) do
    {:ok, report} = CheckMyFeed.check_probes(probes)
    Enum.map(report.findings, & &1.detail)
  end

  test "good artwork and a matching enclosure have no findings" do
    probes =
      Map.merge(
        artwork({:ok, @good_image}),
        enclosure({:ok, %{status: 200, length: 123, type: "audio/mpeg"}})
      )

    assert {:ok, report} = CheckMyFeed.check_probes(probes)
    assert report.findings == []
    assert report.not_applicable == []
    assert "apple.artwork.size" in Enum.map(report.passed, & &1.id)
  end

  test "nothing probed means every probe rule is not applicable" do
    assert {:ok, report} = CheckMyFeed.check_probes(%{})
    assert report.findings == [] and report.passed == []
    assert length(report.not_applicable) == length(CheckMyFeed.Rules.Probes.rules())
  end

  test "probe rules aren't part of the feed text check" do
    probe_ids = Enum.map(CheckMyFeed.Rules.Probes.rules(), & &1.id)
    refute Enum.any?(CheckMyFeed.Rules.all(), &(&1.id in probe_ids))
  end

  describe "artwork" do
    test "a download error" do
      assert ids(artwork({:error, "HTTP 404"})) == ["apple.artwork.download"]

      assert details(artwork({:error, "HTTP 404"})) == [
               "Artwork could not be downloaded: HTTP 404."
             ]
    end

    test "file type and extension" do
      assert ids(artwork({:ok, %{@good_image | format: "GIF"}})) == ["apple.artwork.file_type"]

      assert ids(artwork("https://example.com/cover.png", {:ok, @good_image})) == [
               "apple.artwork.extension"
             ]

      assert ids(artwork("https://example.com/cover", {:ok, @good_image})) == []
      assert ids(artwork("https://example.com/cover.JPEG?v=2", {:ok, @good_image})) == []
    end

    test "size and square" do
      assert ids(artwork({:ok, %{@good_image | width: 1000, height: 1000}})) == [
               "apple.artwork.size"
             ]

      assert ids(artwork({:ok, %{@good_image | width: 3001, height: 3001}})) == [
               "apple.artwork.size"
             ]

      assert ids(artwork({:ok, %{@good_image | width: 1500, height: 1400}})) == [
               "apple.artwork.square"
             ]
    end

    test "colorspace, alpha and dpi" do
      assert ids(artwork({:ok, %{@good_image | colorspace: "CMYK"}})) == [
               "apple.artwork.colorspace"
             ]

      assert ids(artwork({:ok, %{@good_image | colorspace: "RGB"}})) == []
      assert ids(artwork({:ok, %{@good_image | alpha: true}})) == ["apple.artwork.alpha"]
      assert ids(artwork({:ok, %{@good_image | dpi: 300.0}})) == ["apple.artwork.dpi"]
      assert ids(artwork({:ok, %{@good_image | dpi: nil, colorspace: nil}})) == []
    end
  end

  describe "enclosures" do
    test "unreachable" do
      assert ids(enclosure({:ok, %{status: 404, length: nil, type: nil}})) == [
               "rss2.enclosure.reachable"
             ]

      assert details(enclosure({:error, "timeout"})) == [
               "Item 1: the media file could not be reached: timeout."
             ]
    end

    test "length and type must match the server's" do
      assert ids(enclosure({:ok, %{status: 200, length: 999, type: "audio/mpeg"}})) == [
               "rss2.enclosure.length_matches"
             ]

      assert ids(enclosure({:ok, %{status: 200, length: 123, type: "application/octet-stream"}})) ==
               [
                 "rss2.enclosure.type_matches"
               ]

      assert ids(
               enclosure({:ok, %{status: 200, length: 123, type: "Audio/MPEG; charset=binary"}})
             ) == []

      assert ids(enclosure({:ok, %{status: 200, length: nil, type: nil}})) == []
    end
  end
end
