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

  test "only the rules for what was probed run" do
    assert {:ok, %{findings: [], passed: [], not_applicable: []}} = CheckMyFeed.check_probes(%{})

    {:ok, report} = CheckMyFeed.check_probes(%{artwork: []})
    ids = Enum.map(report.not_applicable, & &1.id)
    assert "apple.artwork.size" in ids
    refute Enum.any?(ids, &String.starts_with?(&1, "apple.audio."))
    refute Enum.any?(ids, &String.starts_with?(&1, "rss2.enclosure."))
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

  describe "audio" do
    @good_audio %{
      codec: "aac",
      container: "mp4",
      sample_rate: 44_100,
      channels: 2,
      bit_rate: 128_000,
      loudness: -16.3,
      true_peak: -1.5,
      seconds: 62.0
    }

    defp audio(result),
      do: %{audio: [%{label: "“Episode 1”", url: "https://example.com/1.m4a", result: result}]}

    test "good AAC in MP4 has no findings" do
      assert {:ok, report} = CheckMyFeed.check_probes(audio({:ok, @good_audio}))
      assert report.findings == []
      assert Enum.all?(report.passed, &String.starts_with?(&1.id, "apple.audio."))
    end

    test "download errors and an MP4 index at the end" do
      assert ids(audio({:error, "HTTP 404"})) == ["apple.audio.download"]
      assert ids(audio({:error, :index_at_end})) == ["apple.audio.streamable"]
    end

    test "format and the AAC recommendation" do
      assert ids(audio({:ok, %{@good_audio | codec: "opus"}})) == ["apple.audio.format"]

      assert ids(audio({:ok, %{@good_audio | codec: "mp3", container: "mp3"}})) == [
               "apple.audio.aac"
             ]

      assert ids(audio({:ok, %{@good_audio | container: "adts"}})) == ["apple.audio.aac"]
    end

    test "sample rate and bit rate by channels" do
      assert ids(audio({:ok, %{@good_audio | sample_rate: 32_000}})) == [
               "apple.audio.sample_rate"
             ]

      assert ids(audio({:ok, %{@good_audio | bit_rate: 320_000}})) == ["apple.audio.bit_rate"]
      assert ids(audio({:ok, %{@good_audio | channels: 1, bit_rate: 96_000}})) == []

      assert ids(audio({:ok, %{@good_audio | channels: 1, bit_rate: 160_000}})) == [
               "apple.audio.bit_rate"
             ]

      assert ids(audio({:ok, %{@good_audio | sample_rate: 24_000, bit_rate: 96_000}})) == []
    end

    test "loudness and true peak, measured on the first seconds" do
      assert details(audio({:ok, %{@good_audio | loudness: -20.04}})) == [
               "“Episode 1” measures -20.0 LKFS (on the first 62 seconds)."
             ]

      assert ids(audio({:ok, %{@good_audio | true_peak: -0.2}})) == ["apple.audio.true_peak"]

      assert ids(audio({:ok, %{@good_audio | loudness: nil, true_peak: nil, bit_rate: nil}})) ==
               []
    end
  end
end
