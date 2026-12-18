defmodule AppleMusicFeed.LegacyCatalog do
  @moduledoc false

  alias AppleMusicFeed.{Client, Config}

  def get_charts(opts) do
    config = Config.load(opts)
    types = Keyword.get(opts, :types, ["songs"])

    params =
      opts
      |> Keyword.take([:chart, :genre, :limit, :offset, :l, :with])
      |> Keyword.put(:types, types)
      |> normalize_list_options([:types, :with])

    request("/v1/catalog/#{config.storefront}/charts", opts, params)
  end

  def get_featured_playlists(ids, opts) do
    config = Config.load(opts)

    request("/v1/catalog/#{config.storefront}/playlists", opts, %{
      ids: Enum.join(ids, ","),
      limit: length(ids)
    })
  end

  def get_new_releases(ids, opts) do
    config = Config.load(opts)
    request("/v1/catalog/#{config.storefront}/albums", opts, %{ids: Enum.join(ids, ",")})
  end

  def get_top_songs(ids, opts) do
    config = Config.load(opts)
    request("/v1/catalog/#{config.storefront}/songs", opts, %{ids: Enum.join(ids, ",")})
  end

  def get_genres(opts) do
    config = Config.load(opts)
    params = Keyword.take(opts, [:l]) |> Map.new()
    request("/v1/catalog/#{config.storefront}/genres", opts, params)
  end

  def get_editorial_mixes(opts) do
    config = Config.load(opts)
    params = Keyword.take(opts, [:limit, :offset, :l]) |> Map.new()
    request("/v1/catalog/#{config.storefront}/stations", opts, params)
  end

  def get_recommendations(opts) do
    params =
      opts
      |> Keyword.take([:ids, :include, :extend, :limit, :offset, :l])
      |> normalize_list_options([:ids, :include, :extend])

    request("/v1/me/recommendations", opts, params)
  end

  def get_playlist(id, opts) do
    config = Config.load(opts)

    request(
      "/v1/catalog/#{config.storefront}/playlists/#{encode_segment(id)}",
      opts,
      resource_params(opts)
    )
  end

  def get_playlist_tracks(id, opts) do
    config = Config.load(opts)
    params = Keyword.take(opts, [:limit, :offset, :l]) |> Map.new()

    request(
      "/v1/catalog/#{config.storefront}/playlists/#{encode_segment(id)}/tracks",
      opts,
      params
    )
  end

  defp request(path, opts, params) do
    existing = opts |> Keyword.get(:params, %{}) |> Map.new()
    params = Map.new(params)
    Client.get(path, Keyword.put(opts, :params, Map.merge(existing, params)))
  end

  defp resource_params(opts) do
    opts
    |> Keyword.take([:include, :extend, :l])
    |> normalize_list_options([:include, :extend])
    |> Map.new()
  end

  defp normalize_list_options(opts, keys) do
    Enum.reduce(keys, opts, fn key, acc ->
      case Keyword.get(acc, key) do
        value when is_list(value) -> Keyword.put(acc, key, Enum.join(value, ","))
        _ -> acc
      end
    end)
  end

  defp encode_segment(value), do: URI.encode(value, &URI.char_unreserved?/1)
end
