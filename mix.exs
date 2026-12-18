defmodule AppleMusicFeed.MixProject do
  use Mix.Project

  @version "0.4.0"
  @source_url "https://github.com/dl-alexandre/apple_music_feed"

  def project do
    [
      app: :apple_music_feed,
      version: @version,
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      elixirc_paths: elixirc_paths(Mix.env()),
      description: description(),
      package: package(),
      docs: docs(),
      source_url: @source_url
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto, :public_key],
      mod: {AppleMusicFeed.Application, []}
    ]
  end

  defp deps do
    [
      {:req, ">= 0.6.1 and < 1.0.0"},
      {:jason, "~> 1.4"},
      {:jose, ">= 1.11.13 and < 2.0.0"},
      # Enforce patched HTTP dependencies even when the host app keeps an older lock.
      {:mint, "~> 1.12", runtime: false},
      {:hpax, ">= 1.1.1 and < 2.0.0", runtime: false},
      {:bypass, "~> 2.1", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp description do
    "Elixir client for Apple Music Feed bulk export discovery, pagination, and streaming downloads."
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(lib mix.exs README.md CHANGELOG.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"],
      source_ref: "v#{@version}",
      groups_for_modules: [
        Auth: [AppleMusicFeed.Config, AppleMusicFeed.Token, AppleMusicFeed.TokenCache],
        HTTP: [AppleMusicFeed.Client, AppleMusicFeed.FeedClient],
        API: [AppleMusicFeed],
        Compatibility: [AppleMusicFeed.LegacyCatalog],
        Errors: [AppleMusicFeed.Error]
      ]
    ]
  end
end
