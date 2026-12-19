defmodule AppleMusicFeed do
  @moduledoc """
  Elixir client for Apple Music Feed bulk exports through Apple's Apple Media Feed API.

  The feed provides daily Parquet catalog exports. The API client discovers the latest
  export, pages through its parts, and streams a part to a local file:

      {:ok, latest} = AppleMusicFeed.get_latest_export("album")
      export_id = hd(latest["data"])["id"]
      {:ok, parts} = AppleMusicFeed.get_all_export_parts(export_id)
      {:ok, path} = AppleMusicFeed.download_part(hd(parts), "tmp/albums.parquet")

  Apple Music Feed uses `https://api.media.apple.com`. `:feed_base_url` can override
  that host for testing. The old `:base_url` option remains the catalog host for
  compatibility calls; its default is `https://api.music.apple.com`.

  ## Configuration

      config :apple_music_feed,
        team_id: System.get_env("APPLE_TEAM_ID"),
        key_id: System.get_env("MUSIC_KEY_ID"),
        private_key_path: System.get_env("MUSIC_PRIVATE_KEY_PATH"),
        feed_base_url: "https://api.media.apple.com"

  Apple Music Feed is licensed by Apple for publicly promoting Apple Music content
  within an app. Review Apple's terms before using or retaining export data.

  The catalog methods from versions through 0.3.x remain available as deprecated
  compatibility calls. New online catalog integrations should use `apple_music_api`.
  See the README migration table for call mappings.
  """

  alias AppleMusicFeed.{FeedClient, LegacyCatalog, Token}

  @type opts :: keyword()
  @type response :: {:ok, map()} | {:error, term()}

  @feed_ids ["album", "song", "artist", "popularityTopChartAlbums", "popularityTopChartSongs"]

  @doc "Return a generated Apple developer token."
  @spec token(opts) :: {:ok, String.t()} | {:error, term()}
  def token(opts \\ []), do: Token.access_token(opts)

  @doc "Fetch metadata for the latest export of a documented Apple Music Feed dataset."
  @spec get_latest_export(String.t(), opts) :: response
  def get_latest_export(feed_id, opts \\ []) when is_binary(feed_id) do
    if feed_id in @feed_ids do
      FeedClient.get("/v1/feed/#{feed_id}/latest", opts)
    else
      {:error, {:invalid_feed_id, feed_id}}
    end
  end

  @doc """
  Fetch one page of export part resources.

  The documented endpoint accepts `:limit` and `:offset`; defaults are 100 and 0.
  `resources.parts` contains each part's `attributes.exportLocation`.
  """
  @spec get_export_parts(String.t(), opts) :: response
  def get_export_parts(export_id, opts \\ []) when is_binary(export_id) do
    params = parts_params(opts)
    FeedClient.get(parts_path(export_id), Keyword.put(opts, :params, params))
  end

  @doc """
  Fetch every page of parts for an export and return the expanded part resources.

  Pagination follows Apple's `next` path and repeats the requested `:limit` on each
  page. The helper stops on a repeated/invalid path rather than following an
  unexpected location.
  """
  @spec get_all_export_parts(String.t(), opts) :: {:ok, [map()]} | {:error, term()}
  def get_all_export_parts(export_id, opts \\ []) when is_binary(export_id) do
    path = parts_path(export_id)
    params = parts_params(opts)

    with {:ok, body} <- FeedClient.get(path, Keyword.put(opts, :params, params)),
         {:ok, parts} <- part_resources(body) do
      collect_parts(body, path, opts, params.limit, MapSet.new([path]), [parts], 1)
    end
  end

  @doc """
  Stream a feed part to `destination` without buffering the Parquet file in memory.

  Accepts an `exportLocation` URL or an expanded part resource returned by
  `get_all_export_parts/2`. Only HTTPS URLs on the default HTTPS port are accepted.
  Downloads are unauthenticated because `exportLocation` is a time-limited signed
  URL. Redirects are followed manually, without credentials, and are limited to five.
  """
  @spec download_part(map() | String.t(), Path.t(), opts) ::
          {:ok, Path.t()} | {:error, term()}
  def download_part(part_or_url, destination, opts \\ []) when is_binary(destination) do
    with {:ok, url} <- export_location(part_or_url) do
      FeedClient.download(url, destination, opts)
    end
  end

  @doc """
  Compatibility call from `apple_music_feed` 0.3.x. Use
  `AppleMusicAPI.get_charts/1` from the `apple_music_api` package.
  """
  @deprecated "Use AppleMusicAPI.get_charts/1 from apple_music_api."
  @spec get_charts(opts) :: response
  def get_charts(opts \\ []), do: LegacyCatalog.get_charts(opts)

  @doc "Use `AppleMusicAPI.get_featured_playlists/2` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_featured_playlists/2 from apple_music_api."
  @spec get_featured_playlists([String.t()], opts) :: response
  def get_featured_playlists(playlist_ids, opts \\ []) when is_list(playlist_ids),
    do: LegacyCatalog.get_featured_playlists(playlist_ids, opts)

  @doc "Use `AppleMusicAPI.get_new_releases/2` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_new_releases/2 from apple_music_api."
  @spec get_new_releases([String.t()], opts) :: response
  def get_new_releases(album_ids, opts \\ []) when is_list(album_ids),
    do: LegacyCatalog.get_new_releases(album_ids, opts)

  @doc "Use `AppleMusicAPI.get_top_songs/2` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_top_songs/2 from apple_music_api."
  @spec get_top_songs([String.t()], opts) :: response
  def get_top_songs(song_ids, opts \\ []) when is_list(song_ids),
    do: LegacyCatalog.get_top_songs(song_ids, opts)

  @doc "Use `AppleMusicAPI.get_genres/1` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_genres/1 from apple_music_api."
  @spec get_genres(opts) :: response
  def get_genres(opts \\ []), do: LegacyCatalog.get_genres(opts)

  @doc "Use `AppleMusicAPI.get_editorial_mixes/1` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_editorial_mixes/1 from apple_music_api."
  @spec get_editorial_mixes(opts) :: response
  def get_editorial_mixes(opts \\ []), do: LegacyCatalog.get_editorial_mixes(opts)

  @doc "Use `AppleMusicAPI.get_recommendations/1` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_recommendations/1 from apple_music_api."
  @spec get_recommendations(opts) :: response
  def get_recommendations(opts \\ []), do: LegacyCatalog.get_recommendations(opts)

  @doc "Use `AppleMusicAPI.get_playlist/2` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_playlist/2 from apple_music_api."
  @spec get_playlist(String.t(), opts) :: response
  def get_playlist(id, opts \\ []) when is_binary(id), do: LegacyCatalog.get_playlist(id, opts)

  @doc "Use `AppleMusicAPI.get_playlist_tracks/2` from `apple_music_api`."
  @deprecated "Use AppleMusicAPI.get_playlist_tracks/2 from apple_music_api."
  @spec get_playlist_tracks(String.t(), opts) :: response
  def get_playlist_tracks(id, opts \\ []) when is_binary(id),
    do: LegacyCatalog.get_playlist_tracks(id, opts)

  defp collect_parts(body, expected_path, opts, limit, seen, pages, page_count) do
    case next_path(body) do
      nil ->
        {:ok, pages |> Enum.reverse() |> List.flatten()}

      _next when page_count >= 10_000 ->
        {:error, :too_many_pages}

      next ->
        with :ok <- validate_next_page(next, expected_path, seen),
             page_opts = opts |> Keyword.delete(:offset) |> Keyword.put(:params, %{limit: limit}),
             {:ok, next_body} <- FeedClient.get(next, page_opts),
             {:ok, parts} <- part_resources(next_body) do
          collect_parts(
            next_body,
            expected_path,
            opts,
            limit,
            MapSet.put(seen, next),
            [parts | pages],
            page_count + 1
          )
        end
    end
  end

  defp part_resources(%{"data" => data, "resources" => %{"parts" => resources}})
       when is_list(data) and is_map(resources) do
    data
    |> Enum.map(fn
      %{"id" => id} = reference -> Map.get(resources, id, reference)
      _ -> nil
    end)
    |> validate_parts()
  end

  defp part_resources(%{"resources" => %{"parts" => resources}}) when is_map(resources),
    do: validate_parts(Map.values(resources))

  defp part_resources(%{"data" => data}) when is_list(data), do: validate_parts(data)
  defp part_resources(_), do: {:error, :invalid_parts_response}

  defp validate_parts(parts) do
    if Enum.all?(parts, &is_map/1), do: {:ok, parts}, else: {:error, :invalid_parts_response}
  end

  defp next_path(%{"next" => next}) when is_binary(next), do: next
  defp next_path(%{"links" => %{"next" => next}}) when is_binary(next), do: next
  defp next_path(_), do: nil

  defp validate_next_page(next, expected_path, seen) do
    cond do
      not valid_parts_next?(next, expected_path) -> {:error, :invalid_next_page}
      MapSet.member?(seen, next) -> {:error, :pagination_loop}
      true -> :ok
    end
  end

  defp valid_parts_next?(next, expected_path) do
    case URI.new(next) do
      {:ok, %URI{scheme: nil, authority: nil, path: ^expected_path, fragment: nil}} -> true
      _ -> false
    end
  end

  defp parts_params(opts) do
    params = opts |> Keyword.get(:params, %{}) |> Map.new()

    params
    |> Map.put(:limit, Keyword.get(opts, :limit, Map.get(params, :limit, 100)))
    |> Map.put(:offset, Keyword.get(opts, :offset, Map.get(params, :offset, 0)))
  end

  defp parts_path(export_id), do: "/v1/feed/exports/#{encode_segment(export_id)}/parts"

  defp encode_segment(value), do: URI.encode(value, &URI.char_unreserved?/1)

  defp export_location(url) when is_binary(url), do: {:ok, url}

  defp export_location(%{"attributes" => %{"exportLocation" => url}}) when is_binary(url),
    do: {:ok, url}

  defp export_location(%{"exportLocation" => url}) when is_binary(url), do: {:ok, url}
  defp export_location(_), do: {:error, :missing_export_location}
end
