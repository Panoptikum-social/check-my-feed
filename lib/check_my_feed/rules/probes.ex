defmodule CheckMyFeed.Rules.Probes do
  @moduledoc """
  Rules on what the feed points to, judged from measurements the caller
  takes: the library itself still downloads nothing. See
  `CheckMyFeed.check_probes/2` for the shape of the measurements.

  The artwork and audio rules come from Apple's artwork guide and audio
  requirements, the enclosure rules from RSS 2.0 (length is the file size in
  bytes, type its MIME type).

  Only the rules for what was probed run: each rule belongs to one key of the
  probes map (`:artwork`, `:enclosures`, `:audio`).
  """

  use Gettext, backend: CheckMyFeed.Gettext

  alias CheckMyFeed.Rule

  @artwork "https://podcasters.apple.com/artwork-guide"
  @rss2 "https://www.rssboard.org/rss-specification#ltenclosuregtSubelementOfLtitemgt"
  @audio "https://podcasters.apple.com/support/audio-requirements"

  # rule id prefix => the probes key the rule judges
  @keys [{"apple.artwork.", :artwork}, {"rss2.enclosure.", :enclosures}, {"apple.audio.", :audio}]

  @audio_codecs ["mp3", "aac"]
  @low_sample_rates [22_050, 24_000]
  @high_sample_rates [44_100, 48_000]
  # kbps by {channels, sample rate band}
  @bit_rates %{
    {1, :low} => 40..80,
    {1, :high} => 64..128,
    {2, :low} => 80..160,
    {2, :high} => 128..256
  }
  @loudness -16.0
  @loudness_tolerance 1.0
  @max_true_peak -1.0

  @min_pixels 1400
  @max_pixels 3000
  @image_formats ["JPEG", "PNG"]
  @extensions %{"JPEG" => [".jpg", ".jpeg"], "PNG" => [".png"]}
  @rgb ["RGB", "SRGB"]

  @doc "The rules that judge the keys present in `probes`."
  def rules_for(probes) do
    for rule <- rules(), key(rule) in Map.keys(probes), do: rule
  end

  defp key(rule) do
    Enum.find_value(@keys, fn {prefix, key} ->
      if String.starts_with?(rule.id, prefix), do: key
    end)
  end

  def rules do
    [
      rule(
        "apple.artwork.download",
        :apple,
        :error,
        @artwork,
        dgettext(
          "rules",
          "The artwork must be downloadable; Apple Podcasts won't show a cover it can't fetch."
        ),
        &artwork_download/1
      ),
      rule(
        "apple.artwork.file_type",
        :apple,
        :error,
        @artwork,
        dgettext("rules", "Artwork must be a JPEG or PNG image."),
        &artwork_file_type/1
      ),
      rule(
        "apple.artwork.extension",
        :apple,
        :warning,
        @artwork,
        dgettext(
          "rules",
          "The artwork's file extension must match its real file type (.jpg or .jpeg for " <>
            "JPEG, .png for PNG)."
        ),
        &artwork_extension/1
      ),
      rule(
        "apple.artwork.size",
        :apple,
        :error,
        @artwork,
        dgettext("rules", "Artwork must be between %{min} × %{min} and %{max} × %{max} pixels.",
          min: @min_pixels,
          max: @max_pixels
        ),
        &artwork_size/1
      ),
      rule(
        "apple.artwork.square",
        :apple,
        :error,
        @artwork,
        dgettext("rules", "Artwork must be square."),
        &artwork_square/1
      ),
      rule(
        "apple.artwork.colorspace",
        :apple,
        :warning,
        @artwork,
        dgettext("rules", "Artwork must be in the RGB colorspace (not CMYK or grayscale)."),
        &artwork_colorspace/1
      ),
      rule(
        "apple.artwork.alpha",
        :apple,
        :warning,
        @artwork,
        dgettext("rules", "Artwork must not have an alpha channel (transparency)."),
        &artwork_alpha/1
      ),
      rule(
        "apple.artwork.dpi",
        :apple,
        :info,
        @artwork,
        dgettext("rules", "Apple asks for artwork at 72 dpi."),
        &artwork_dpi/1
      ),
      rule(
        "rss2.enclosure.reachable",
        :rss2,
        :error,
        @rss2,
        dgettext("rules", "An episode's media file must be reachable at its enclosure url."),
        &enclosure_reachable/1
      ),
      rule(
        "rss2.enclosure.length_matches",
        :rss2,
        :warning,
        @rss2,
        dgettext(
          "rules",
          "An enclosure's length must be the media file's size in bytes, as the server " <>
            "reports it. Apps use it to show download sizes and to resume downloads."
        ),
        &enclosure_length/1
      ),
      rule(
        "rss2.enclosure.type_matches",
        :rss2,
        :warning,
        @rss2,
        dgettext(
          "rules",
          "An enclosure's type must be the media file's MIME type, as the server reports it."
        ),
        &enclosure_type/1
      ),
      rule(
        "apple.audio.download",
        :apple,
        :error,
        @audio,
        dgettext("rules", "The episode's media file must be downloadable."),
        &audio_download/1
      ),
      rule(
        "apple.audio.streamable",
        :apple,
        :warning,
        @audio,
        dgettext(
          "rules",
          "An MP4 file should keep its index (the moov atom) at the start (\"fast start\"); " <>
            "otherwise apps can't start playing before the whole file is downloaded."
        ),
        &audio_streamable/1
      ),
      rule(
        "apple.audio.format",
        :apple,
        :error,
        @audio,
        dgettext("rules", "For RSS feeds, Apple Podcasts accepts MP3 or AAC audio."),
        &audio_format/1
      ),
      rule(
        "apple.audio.aac",
        :apple,
        :info,
        @audio,
        dgettext(
          "rules",
          "Apple strongly recommends AAC over MP3 (better quality at the same bit rate), " <>
            "and AAC in MP4 rather than ADTS (more efficient streaming, accurate seeking)."
        ),
        &audio_aac/1
      ),
      rule(
        "apple.audio.sample_rate",
        :apple,
        :warning,
        @audio,
        dgettext(
          "rules",
          "Apple's bit rate table covers sample rates of 22.05, 24, 44.1 and 48 kHz."
        ),
        &audio_sample_rate/1
      ),
      rule(
        "apple.audio.bit_rate",
        :apple,
        :warning,
        @audio,
        dgettext(
          "rules",
          "Bit rates by channels and sample rate: mono 40-80 kbps (22.05/24 kHz) or " <>
            "64-128 kbps (44.1/48 kHz), stereo 80-160 or 128-256 kbps."
        ),
        &audio_bit_rate/1
      ),
      rule(
        "apple.audio.loudness",
        :apple,
        :info,
        @audio,
        dgettext(
          "rules",
          "Apple's best practice is an overall loudness around -16 LKFS (+/- 1 dB). " <>
            "Measured here on the first part of the file only."
        ),
        &audio_loudness/1
      ),
      rule(
        "apple.audio.true_peak",
        :apple,
        :warning,
        @audio,
        dgettext(
          "rules",
          "The true peak shouldn't exceed -1 dBFS. Measured here on the first part of the file only."
        ),
        &audio_true_peak/1
      )
    ]
  end

  defp rule(id, standard, severity, spec_url, description, check) do
    %Rule{
      id: id,
      standard: standard,
      severity: severity,
      description: description,
      spec_url: spec_url,
      check: check
    }
  end

  defp if_any([], _fun), do: :not_applicable
  defp if_any(things, fun), do: fun.(things)

  ## Artwork

  defp artwork(probes), do: Map.get(probes, :artwork, [])

  # The images that could be measured, [{label, url, image}].
  defp measured(probes) do
    for %{label: label, url: url, result: {:ok, image}} <- artwork(probes),
        do: {label, url, image}
  end

  defp artwork_download(probes) do
    if_any(artwork(probes), fn images ->
      for %{label: label, result: {:error, reason}} <- images,
          do:
            dgettext("rules", "%{label} could not be downloaded: %{reason}.",
              label: label,
              reason: reason
            )
    end)
  end

  defp artwork_file_type(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{format: format}} <- images,
          format not in @image_formats,
          do: dgettext("rules", "%{label} is a %{format} image.", label: label, format: format)
    end)
  end

  defp artwork_extension(probes) do
    images =
      for {label, url, %{format: format}} <- measured(probes),
          format in @image_formats,
          extension = extension(url),
          extension != "",
          do: {label, format, extension}

    if_any(images, fn images ->
      for {label, format, extension} <- images,
          extension not in @extensions[format],
          do:
            dgettext("rules", "%{label} is a %{format} image but its file ends in %{extension}.",
              label: label,
              format: format,
              extension: extension
            )
    end)
  end

  defp artwork_size(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{width: width, height: height}} <- images,
          not (width in @min_pixels..@max_pixels and height in @min_pixels..@max_pixels),
          do:
            dgettext("rules", "%{label} is %{width} × %{height} pixels.",
              label: label,
              width: width,
              height: height
            )
    end)
  end

  defp artwork_square(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{width: width, height: height}} <- images,
          width != height,
          do:
            dgettext("rules", "%{label} is %{width} × %{height} pixels, not square.",
              label: label,
              width: width,
              height: height
            )
    end)
  end

  defp artwork_colorspace(probes) do
    images =
      for {label, _url, %{colorspace: colorspace}} <- measured(probes),
          colorspace,
          do: {label, colorspace}

    if_any(images, fn images ->
      for {label, colorspace} <- images,
          String.upcase(colorspace) not in @rgb,
          do:
            dgettext("rules", "%{label} is in the %{colorspace} colorspace.",
              label: label,
              colorspace: colorspace
            )
    end)
  end

  defp artwork_alpha(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{alpha: true}} <- images,
          do: dgettext("rules", "%{label} has an alpha channel.", label: label)
    end)
  end

  defp artwork_dpi(probes) do
    images = for {label, _url, %{dpi: dpi}} <- measured(probes), dpi, do: {label, dpi}

    if_any(images, fn images ->
      for {label, dpi} <- images,
          round(dpi) != 72,
          do: dgettext("rules", "%{label} is at %{dpi} dpi.", label: label, dpi: round(dpi))
    end)
  end

  defp extension(url) do
    case URI.parse(url).path do
      nil -> ""
      path -> path |> Path.extname() |> String.downcase()
    end
  end

  ## Enclosures

  defp enclosures(probes), do: Map.get(probes, :enclosures, [])

  defp responses(probes) do
    for %{result: {:ok, %{status: status} = response}} = enclosure <- enclosures(probes),
        status in 200..299,
        do: {enclosure, response}
  end

  defp enclosure_reachable(probes) do
    if_any(enclosures(probes), fn enclosures ->
      for %{label: label, result: result} <- enclosures,
          detail = unreachable(label, result),
          do: detail
    end)
  end

  defp unreachable(_label, {:ok, %{status: status}}) when status in 200..299, do: nil

  defp unreachable(label, {:ok, %{status: status}}),
    do:
      dgettext("rules", "%{label}: the media file answers with HTTP %{status}.",
        label: label,
        status: status
      )

  defp unreachable(label, {:error, reason}),
    do:
      dgettext("rules", "%{label}: the media file could not be reached: %{reason}.",
        label: label,
        reason: reason
      )

  defp enclosure_length(probes) do
    lengths =
      for {%{label: label, feed_length: feed_length}, %{length: length}} <- responses(probes),
          is_integer(length),
          do: {label, feed_length, length}

    if_any(lengths, fn lengths ->
      for {label, feed_length, length} <- lengths,
          Integer.to_string(length) != String.trim(feed_length || ""),
          do:
            dgettext("rules", "%{label}: the feed says %{feed} bytes, the server %{server}.",
              label: label,
              feed: inspect(feed_length),
              server: length
            )
    end)
  end

  defp enclosure_type(probes) do
    types =
      for {%{label: label, feed_type: feed_type}, %{type: type}} <- responses(probes),
          is_binary(type),
          do: {label, feed_type, type}

    if_any(types, fn types ->
      for {label, feed_type, type} <- types,
          base_type(type) != base_type(feed_type || ""),
          do:
            dgettext("rules", "%{label}: the feed says %{feed}, the server %{server}.",
              label: label,
              feed: inspect(feed_type),
              server: inspect(base_type(type))
            )
    end)
  end

  defp base_type(type),
    do: type |> String.split(";") |> hd() |> String.trim() |> String.downcase()

  ## Audio

  defp audio(probes), do: Map.get(probes, :audio, [])

  # The files that could be read, [{label, measurement}].
  defp audio_measured(probes) do
    for %{label: label, result: {:ok, measurement}} <- audio(probes), do: {label, measurement}
  end

  defp audio_download(probes) do
    if_any(audio(probes), fn files ->
      for %{label: label, result: {:error, reason}} <- files,
          is_binary(reason),
          do:
            dgettext("rules", "%{label}: the media file could not be downloaded: %{reason}.",
              label: label,
              reason: reason
            )
    end)
  end

  defp audio_streamable(probes) do
    if_any(audio(probes), fn files ->
      for %{label: label, result: {:error, :index_at_end}} <- files,
          do:
            dgettext("rules", "%{label}: the MP4 file keeps its index at the end.", label: label)
    end)
  end

  defp audio_format(probes) do
    if_any(audio_measured(probes), fn files ->
      for {label, %{codec: codec}} <- files,
          codec not in @audio_codecs,
          do: dgettext("rules", "%{label} is %{codec} audio.", label: label, codec: codec)
    end)
  end

  defp audio_aac(probes) do
    files =
      for {label, %{codec: codec} = file} <- audio_measured(probes),
          codec in @audio_codecs,
          do: {label, file}

    if_any(files, fn files ->
      for {label, file} <- files, detail = aac_hint(label, file), do: detail
    end)
  end

  defp aac_hint(label, %{codec: "mp3"}), do: dgettext("rules", "%{label} is MP3.", label: label)

  defp aac_hint(label, %{codec: "aac", container: "adts"}),
    do: dgettext("rules", "%{label} is AAC in ADTS.", label: label)

  defp aac_hint(_label, _file), do: nil

  defp audio_sample_rate(probes) do
    files =
      for {label, %{sample_rate: rate}} <- audio_measured(probes),
          is_integer(rate),
          do: {label, rate}

    if_any(files, fn files ->
      for {label, rate} <- files,
          rate not in (@low_sample_rates ++ @high_sample_rates),
          do:
            dgettext("rules", "%{label} has a sample rate of %{rate} kHz.",
              label: label,
              rate: rate / 1000
            )
    end)
  end

  defp audio_bit_rate(probes) do
    files =
      for {label, %{bit_rate: bit_rate, channels: channels, sample_rate: rate}} <-
            audio_measured(probes),
          is_integer(bit_rate) and channels in [1, 2],
          band = sample_rate_band(rate),
          do: {label, div(bit_rate, 1000), channels, band}

    if_any(files, fn files ->
      for {label, kbps, channels, band} <- files,
          range = @bit_rates[{channels, band}],
          kbps not in range,
          do:
            bit_rate_problem(channels,
              label: label,
              kbps: kbps,
              first: range.first,
              last: range.last
            )
    end)
  end

  defp sample_rate_band(rate) when rate in @low_sample_rates, do: :low
  defp sample_rate_band(rate) when rate in @high_sample_rates, do: :high
  defp sample_rate_band(_rate), do: nil

  defp audio_loudness(probes) do
    files =
      for {label, %{loudness: lufs} = file} <- audio_measured(probes),
          is_number(lufs),
          do: {label, lufs, file}

    if_any(files, fn files ->
      for {label, lufs, file} <- files,
          abs(lufs - @loudness) > @loudness_tolerance,
          do: loudness_problem(file, label: label, value: Float.round(lufs * 1.0, 1))
    end)
  end

  defp audio_true_peak(probes) do
    files =
      for {label, %{true_peak: peak} = file} <- audio_measured(probes),
          is_number(peak),
          do: {label, peak, file}

    if_any(files, fn files ->
      for {label, peak, file} <- files,
          peak > @max_true_peak,
          do: true_peak_problem(file, label: label, value: Float.round(peak * 1.0, 1))
    end)
  end

  defp bit_rate_problem(1, binds),
    do:
      dgettext(
        "rules",
        "%{label} has %{kbps} kbps (mono); Apple's range is %{first}-%{last} kbps.",
        binds
      )

  defp bit_rate_problem(_stereo, binds),
    do:
      dgettext(
        "rules",
        "%{label} has %{kbps} kbps (stereo); Apple's range is %{first}-%{last} kbps.",
        binds
      )

  defp loudness_problem(%{seconds: seconds}, binds) when is_number(seconds),
    do:
      dgettext(
        "rules",
        "%{label} measures %{value} LKFS (on the first %{seconds} seconds).",
        [seconds: round(seconds)] ++ binds
      )

  defp loudness_problem(_file, binds),
    do: dgettext("rules", "%{label} measures %{value} LKFS.", binds)

  defp true_peak_problem(%{seconds: seconds}, binds) when is_number(seconds),
    do:
      dgettext(
        "rules",
        "%{label} peaks at %{value} dBFS (on the first %{seconds} seconds).",
        [seconds: round(seconds)] ++ binds
      )

  defp true_peak_problem(_file, binds),
    do: dgettext("rules", "%{label} peaks at %{value} dBFS.", binds)
end
