# AppleMusicFeed

Elixir client for Apple's [Apple Music Feed](https://developer.apple.com/documentation/applemusicfeed), the bulk export service for Apple Music catalog metadata. Apple Music Feed is accessed through the Apple Media Feed API at `https://api.media.apple.com` and returns export metadata, paginated Parquet parts, and short-lived download URLs.

For online catalog searches, resource lookups, charts, and user recommendations, use [`apple_music_api`](https://github.com/dl-alexandre/apple_music_api). This package remains independent and does not depend on that sibling checkout.

## Installation

Add to `mix.exs`:

```elixir
defp deps do
  [
    {:apple_music_feed, "~> 0.4.0"}
  ]
end
```

## Configuration

Apple Music Feed requests use an Apple developer token signed with your Media Services key:

```elixir
config :apple_music_feed,
  team_id: System.get_env("APPLE_TEAM_ID"),
  key_id: System.get_env("MUSIC_KEY_ID"),
  private_key_path: System.get_env("MUSIC_PRIVATE_KEY_PATH"),
  feed_base_url: "https://api.media.apple.com"
```

Use `private_key:` instead of `private_key_path:` to provide the PEM contents. The `:feed_base_url` option defaults to the documented Apple Media Feed host and can be overridden per call for mocked tests.

For compatibility, the existing `:base_url`, `:storefront`, `:token_ttl_seconds`, and `:req_options` settings remain available. `:base_url` continues to mean `https://api.music.apple.com` for deprecated catalog calls; it does not change the new feed host.

## Request an export

The supported feed IDs are `album`, `song`, `artist`, `popularityTopChartAlbums`, and `popularityTopChartSongs`.

```elixir
{:ok, latest} = AppleMusicFeed.get_latest_export("album")
export = hd(latest["data"])

{:ok, parts} = AppleMusicFeed.get_all_export_parts(export["id"], limit: 100)

File.mkdir_p!("tmp/apple-music")

Enum.with_index(parts)
|> Enum.each(fn {part, index} ->
  destination = "tmp/apple-music/album-#{index}.parquet"
  {:ok, ^destination} = AppleMusicFeed.download_part(part, destination)
end)
```

`get_export_parts/2` fetches one page and returns Apple's response, including `data` and `resources.parts`. `get_all_export_parts/2` follows Apple's relative `next` path and returns expanded part resources with `attributes.exportLocation`. `download_part/3` streams one part to disk, so it does not hold an entire Parquet file in memory.

Pass only trusted `exportLocation` values from Apple to the downloader. These temporary signed URLs can redirect to another CDN host. Keep them out of logs. Download them promptly. Downloads require HTTPS on port 443, never include the developer token, and follow at most five HTTPS redirects. Request a new part response if a signed URL expires. The downloader retains only `:pool_timeout`, `:receive_timeout`, and the test `:plug` from `:req_options`. Authenticated API requests stop at redirects.

Apple licenses Apple Music Feed data only for publicly promoting Apple Music content within an app. See [Apple's Apple Music Feed documentation](https://developer.apple.com/documentation/applemusicfeed) and review its use restrictions before retaining or processing exports. Feed files use Parquet; this package downloads them but does not include a Parquet reader.

## Migration from 0.3.x catalog calls

The 0.3.x methods still work with their previous signatures and catalog configuration, but are deprecated. Move catalog work to `apple_music_api`:

| Existing `AppleMusicFeed` call | Replacement in `apple_music_api` |
| --- | --- |
| `get_charts(opts)` | `AppleMusicAPI.get_charts(opts)` |
| `get_featured_playlists(ids, opts)` | `AppleMusicAPI.get_featured_playlists(ids, opts)` |
| `get_new_releases(ids, opts)` | `AppleMusicAPI.get_new_releases(ids, opts)` |
| `get_top_songs(ids, opts)` | `AppleMusicAPI.get_top_songs(ids, opts)` |
| `get_genres(opts)` | `AppleMusicAPI.get_genres(opts)` |
| `get_editorial_mixes(opts)` | `AppleMusicAPI.get_editorial_mixes(opts)` (`get_stations/1`) |
| `get_recommendations(opts)` | `AppleMusicAPI.get_recommendations(opts)` |
| `get_playlist(id, opts)` | `AppleMusicAPI.get_playlist(id, opts)` |
| `get_playlist_tracks(id, opts)` | `AppleMusicAPI.get_playlist_tracks(id, opts)` |

The former `get_featured_playlists/2` and `get_new_releases/2` calls only fetch the IDs supplied; they do not discover editorial rows or new releases. The old `get_editorial_mixes/1` call fetches catalog stations. The replacement keeps those behaviors explicit. Personalized recommendations require `user_token:`, which is sent in Apple's `music-user-token` header.

## License

MIT
