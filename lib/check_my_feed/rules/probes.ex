defmodule CheckMyFeed.Rules.Probes do
  @moduledoc """
  Rules on what the feed points to, judged from measurements the caller
  takes: the library itself still downloads nothing. See
  `CheckMyFeed.check_probes/1` for the shape of the measurements.

  The artwork rules come from Apple's artwork guide, the enclosure rules
  from RSS 2.0 (length is the file size in bytes, type its MIME type).
  """

  alias CheckMyFeed.Rule

  @artwork "https://podcasters.apple.com/artwork-guide"
  @rss2 "https://www.rssboard.org/rss-specification#ltenclosuregtSubelementOfLtitemgt"

  @min_pixels 1400
  @max_pixels 3000
  @image_formats ["JPEG", "PNG"]
  @extensions %{"JPEG" => [".jpg", ".jpeg"], "PNG" => [".png"]}
  @rgb ["RGB", "SRGB"]

  def rules do
    [
      rule(
        "apple.artwork.download",
        :apple,
        :error,
        @artwork,
        "The artwork must be downloadable; Apple Podcasts won't show a cover it can't fetch.",
        &artwork_download/1
      ),
      rule(
        "apple.artwork.file_type",
        :apple,
        :error,
        @artwork,
        "Artwork must be a JPEG or PNG image.",
        &artwork_file_type/1
      ),
      rule(
        "apple.artwork.extension",
        :apple,
        :warning,
        @artwork,
        "The artwork's file extension must match its real file type (.jpg or .jpeg for " <>
          "JPEG, .png for PNG).",
        &artwork_extension/1
      ),
      rule(
        "apple.artwork.size",
        :apple,
        :error,
        @artwork,
        "Artwork must be between #{@min_pixels} × #{@min_pixels} and #{@max_pixels} × " <>
          "#{@max_pixels} pixels.",
        &artwork_size/1
      ),
      rule(
        "apple.artwork.square",
        :apple,
        :error,
        @artwork,
        "Artwork must be square.",
        &artwork_square/1
      ),
      rule(
        "apple.artwork.colorspace",
        :apple,
        :warning,
        @artwork,
        "Artwork must be in the RGB colorspace (not CMYK or grayscale).",
        &artwork_colorspace/1
      ),
      rule(
        "apple.artwork.alpha",
        :apple,
        :warning,
        @artwork,
        "Artwork must not have an alpha channel (transparency).",
        &artwork_alpha/1
      ),
      rule(
        "apple.artwork.dpi",
        :apple,
        :info,
        @artwork,
        "Apple asks for artwork at 72 dpi.",
        &artwork_dpi/1
      ),
      rule(
        "rss2.enclosure.reachable",
        :rss2,
        :error,
        @rss2,
        "An episode's media file must be reachable at its enclosure url.",
        &enclosure_reachable/1
      ),
      rule(
        "rss2.enclosure.length_matches",
        :rss2,
        :warning,
        @rss2,
        "An enclosure's length must be the media file's size in bytes, as the server " <>
          "reports it. Apps use it to show download sizes and to resume downloads.",
        &enclosure_length/1
      ),
      rule(
        "rss2.enclosure.type_matches",
        :rss2,
        :warning,
        @rss2,
        "An enclosure's type must be the media file's MIME type, as the server reports it.",
        &enclosure_type/1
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
          do: "#{label} could not be downloaded: #{reason}."
    end)
  end

  defp artwork_file_type(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{format: format}} <- images,
          format not in @image_formats,
          do: "#{label} is a #{format} image."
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
          do: "#{label} is a #{format} image but its file ends in #{extension}."
    end)
  end

  defp artwork_size(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{width: width, height: height}} <- images,
          not (width in @min_pixels..@max_pixels and height in @min_pixels..@max_pixels),
          do: "#{label} is #{width} × #{height} pixels."
    end)
  end

  defp artwork_square(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{width: width, height: height}} <- images,
          width != height,
          do: "#{label} is #{width} × #{height} pixels, not square."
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
          do: "#{label} is in the #{colorspace} colorspace."
    end)
  end

  defp artwork_alpha(probes) do
    if_any(measured(probes), fn images ->
      for {label, _url, %{alpha: true}} <- images, do: "#{label} has an alpha channel."
    end)
  end

  defp artwork_dpi(probes) do
    images = for {label, _url, %{dpi: dpi}} <- measured(probes), dpi, do: {label, dpi}

    if_any(images, fn images ->
      for {label, dpi} <- images, round(dpi) != 72, do: "#{label} is at #{round(dpi)} dpi."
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
          detail = unreachable(result),
          do: "#{label}: the media file #{detail}."
    end)
  end

  defp unreachable({:ok, %{status: status}}) when status in 200..299, do: nil
  defp unreachable({:ok, %{status: status}}), do: "answers with HTTP #{status}"
  defp unreachable({:error, reason}), do: "could not be reached: #{reason}"

  defp enclosure_length(probes) do
    lengths =
      for {%{label: label, feed_length: feed_length}, %{length: length}} <- responses(probes),
          is_integer(length),
          do: {label, feed_length, length}

    if_any(lengths, fn lengths ->
      for {label, feed_length, length} <- lengths,
          Integer.to_string(length) != String.trim(feed_length || ""),
          do: "#{label}: the feed says #{inspect(feed_length)} bytes, the server #{length}."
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
            "#{label}: the feed says #{inspect(feed_type)}, the server #{inspect(base_type(type))}."
    end)
  end

  defp base_type(type),
    do: type |> String.split(";") |> hd() |> String.trim() |> String.downcase()
end
