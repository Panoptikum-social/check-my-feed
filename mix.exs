defmodule CheckMyFeed.MixProject do
  use Mix.Project

  def project do
    [
      app: :check_my_feed,
      version: "0.1.0",
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      docs: [main: "readme", extras: ["README.md"]]
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp description do
    "Checks a podcast RSS feed against RSS 2.0 and the Apple Podcasts requirements " <>
      "and reports what falls short, with a spec link for every rule."
  end

  defp package do
    [
      licenses: ["AGPL-3.0-or-later"],
      links: %{"Source" => "https://code.informatom.com/Panoptikum/check-my-feed"},
      files: ~w(lib mix.exs README.md LICENSE)
    ]
  end

  defp deps do
    [
      {:quinn, "~> 1.1"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
