defmodule AppleMusicFeed.FeedTest do
  use ExUnit.Case, async: false

  alias AppleMusicFeed.{Config, TestKey}

  setup do
    bypass = Bypass.open()

    opts = [
      team_id: "TEAMID1234",
      key_id: "KEYID56789",
      private_key: TestKey.generate_private_key(),
      feed_base_url: "http://localhost:#{bypass.port}",
      req_options: [retry: false]
    ]

    %{bypass: bypass, opts: opts}
  end

  test "default configuration keeps catalog and media feed hosts distinct" do
    original_env = Application.get_all_env(:apple_music_feed)

    clear_app_env = fn ->
      Application.get_all_env(:apple_music_feed)
      |> Enum.each(fn {key, _value} -> Application.delete_env(:apple_music_feed, key) end)
    end

    clear_app_env.()

    on_exit(fn ->
      clear_app_env.()
      Application.put_all_env(apple_music_feed: original_env)
    end)

    config = Config.load()

    assert config.base_url == "https://api.music.apple.com"
    assert config.feed_base_url == "https://api.media.apple.com"
  end

  test "latest export uses the documented Apple Media Feed host path and developer token", %{
    bypass: bypass,
    opts: opts
  } do
    Bypass.expect_once(bypass, "GET", "/v1/feed/album/latest", fn conn ->
      assert [authorization] = Plug.Conn.get_req_header(conn, "authorization")
      assert String.starts_with?(authorization, "Bearer ")

      json(conn, %{"data" => [%{"id" => "album_2026-12-18", "type" => "exports"}]})
    end)

    assert {:ok, %{"data" => [%{"id" => "album_2026-12-18"}]}} =
             AppleMusicFeed.get_latest_export("album", opts)

    assert {:error, {:invalid_feed_id, "playlist"}} =
             AppleMusicFeed.get_latest_export("playlist", opts)
  end

  test "parts request sends default limit and offset and preserves the resources response", %{
    bypass: bypass,
    opts: opts
  } do
    Bypass.expect_once(bypass, "GET", "/v1/feed/exports/export-1/parts", fn conn ->
      query = Plug.Conn.fetch_query_params(conn).query_params
      assert query["limit"] == "100"
      assert query["offset"] == "0"

      body = %{
        "data" => [%{"id" => "0_part_album", "type" => "parts"}],
        "resources" => %{
          "parts" => %{
            "0_part_album" => %{
              "id" => "0_part_album",
              "type" => "parts",
              "attributes" => %{
                "offset" => 0,
                "exportLocation" => "https://media-feed.cdn-apple.com/part"
              }
            }
          }
        }
      }

      json(conn, body)
    end)

    assert {:ok, %{"resources" => %{"parts" => %{"0_part_album" => _}}}} =
             AppleMusicFeed.get_export_parts("export-1", opts)
  end

  test "all parts follows Apple's next path and expands each resource", %{
    bypass: bypass,
    opts: opts
  } do
    Bypass.expect(bypass, fn conn ->
      query = Plug.Conn.fetch_query_params(conn).query_params
      assert query["limit"] == "1"

      case query["offset"] do
        "0" ->
          body = %{
            "data" => [%{"id" => "part-0", "type" => "parts"}],
            "next" => "/v1/feed/exports/export-1/parts?offset=1",
            "resources" => %{
              "parts" => %{
                "part-0" => %{
                  "id" => "part-0",
                  "type" => "parts",
                  "attributes" => %{"offset" => 0}
                }
              }
            }
          }

          json(conn, body)

        "1" ->
          body = %{
            "data" => [%{"id" => "part-1", "type" => "parts"}],
            "resources" => %{
              "parts" => %{
                "part-1" => %{
                  "id" => "part-1",
                  "type" => "parts",
                  "attributes" => %{"offset" => 1}
                }
              }
            }
          }

          json(conn, body)

        other ->
          flunk("unexpected parts offset: #{inspect(other)}")
      end
    end)

    assert {:ok, parts} =
             AppleMusicFeed.get_all_export_parts("export-1", Keyword.merge(opts, limit: 1))

    assert Enum.map(parts, & &1["id"]) == ["part-0", "part-1"]
  end

  test "signed metadata requests stop before redirects", %{bypass: bypass, opts: opts} do
    Bypass.expect_once(bypass, "GET", "/v1/feed/album/latest", fn conn ->
      conn |> Plug.Conn.put_resp_header("location", "/other") |> Plug.Conn.resp(302, "")
    end)

    assert {:error, %AppleMusicFeed.Error{status: 302}} =
             AppleMusicFeed.get_latest_export(
               "album",
               Keyword.put(opts, :req_options, redirect: true)
             )
  end

  test "a malformed second page cannot silently truncate an export", %{bypass: bypass, opts: opts} do
    Bypass.expect(bypass, fn conn ->
      case Plug.Conn.fetch_query_params(conn).query_params["offset"] do
        "0" ->
          json(conn, %{"data" => [%{"id" => "a"}], "next" => "/v1/feed/exports/x/parts?offset=1"})

        "1" ->
          json(conn, %{"data" => [nil], "resources" => %{"parts" => %{}}})
      end
    end)

    assert {:error, :invalid_parts_response} = AppleMusicFeed.get_all_export_parts("x", opts)
  end

  test "a failed redirect preserves an existing file and leaves no partial download" do
    Req.Test.stub(AppleMusicFeed.MalformedRedirect, fn conn ->
      conn
      |> Plug.Conn.put_resp_header("location", "https://cdn.example:invalid/path")
      |> Plug.Conn.resp(302, "")
    end)

    destination = temporary_destination("original")
    File.write!(destination, "original")
    on_exit(fn -> File.rm(destination) end)
    opts = [req_options: [plug: {Req.Test, AppleMusicFeed.MalformedRedirect}]]

    assert {:error, {:download_error, :invalid_export_location}} =
             AppleMusicFeed.download_part(
               "https://media-feed.cdn-apple.com/part",
               destination,
               opts
             )

    assert File.read!(destination) == "original"

    assert [] ==
             Path.wildcard(
               Path.join(Path.dirname(destination), ".#{Path.basename(destination)}.*.part")
             )
  end

  test "download streams a signed part without forwarding configured authorization", %{opts: opts} do
    Req.Test.stub(AppleMusicFeed.Download, fn conn ->
      assert conn.scheme == :https
      assert conn.host == "media-feed.cdn-apple.com"
      assert Plug.Conn.get_req_header(conn, "authorization") == []
      assert Plug.Conn.get_req_header(conn, "cookie") == []
      assert Plug.Conn.get_req_header(conn, "accept-encoding") == []
      assert conn.query_string == "accessKey=signed-download-key"
      Plug.Conn.resp(conn, 200, "PAR1 test parquet bytes")
    end)

    destination = temporary_destination("download")
    on_exit(fn -> File.rm(destination) end)

    options =
      Keyword.put(opts, :req_options,
        plug: {Req.Test, AppleMusicFeed.Download},
        params: %{credential: "must-not-leak"},
        auth: {:bearer, "must-not-leak"},
        headers: [{"authorization", "Bearer must-not-leak"}, {"cookie", "private"}]
      )

    part = %{
      "attributes" => %{
        "exportLocation" =>
          "https://media-feed.cdn-apple.com/Album/part.parquet?accessKey=signed-download-key"
      }
    }

    assert {:ok, ^destination} = AppleMusicFeed.download_part(part, destination, options)
    assert File.read!(destination) == "PAR1 test parquet bytes"
  end

  test "download follows a cross-host HTTPS redirect without forwarding authorization", %{
    opts: opts
  } do
    Req.Test.stub(AppleMusicFeed.DownloadSuccessRedirect, fn conn ->
      assert Plug.Conn.get_req_header(conn, "authorization") == []

      case conn.host do
        "media-feed.cdn-apple.com" ->
          conn
          |> Plug.Conn.put_resp_header("location", "https://parts-cdn.example/part.parquet")
          |> Plug.Conn.resp(302, "redirect")

        "parts-cdn.example" ->
          Plug.Conn.resp(conn, 200, "PAR1 redirected parquet bytes")
      end
    end)

    destination = temporary_destination("redirect-success")
    on_exit(fn -> File.rm(destination) end)

    options =
      Keyword.put(opts, :req_options, plug: {Req.Test, AppleMusicFeed.DownloadSuccessRedirect})

    assert {:ok, ^destination} =
             AppleMusicFeed.download_part(
               "https://media-feed.cdn-apple.com/part.parquet?accessKey=signed-key",
               destination,
               options
             )

    assert File.read!(destination) == "PAR1 redirected parquet bytes"
  end

  test "download refuses an HTTPS redirect downgrade", %{opts: opts} do
    {:ok, count} = Agent.start_link(fn -> 0 end)

    Req.Test.stub(AppleMusicFeed.DownloadDowngrade, fn conn ->
      Agent.update(count, &(&1 + 1))

      Plug.Conn.put_resp_header(conn, "location", "http://parts-cdn.example/part.parquet")
      |> Plug.Conn.resp(302, "redirect")
    end)

    destination = temporary_destination("redirect-downgrade")
    options = Keyword.put(opts, :req_options, plug: {Req.Test, AppleMusicFeed.DownloadDowngrade})

    assert {:error, {:download_error, :invalid_export_location}} =
             AppleMusicFeed.download_part(
               "https://media-feed.cdn-apple.com/part.parquet?accessKey=signed-key",
               destination,
               options
             )

    assert Agent.get(count, & &1) == 1
    refute File.exists?(destination)
  end

  test "download follows at most five HTTPS redirects and sends no authorization to either host",
       %{
         opts: opts
       } do
    {:ok, count} = Agent.start_link(fn -> 0 end)

    Req.Test.stub(AppleMusicFeed.DownloadRedirect, fn conn ->
      assert Plug.Conn.get_req_header(conn, "authorization") == []
      request_number = Agent.get_and_update(count, fn current -> {current + 1, current + 1} end)

      Plug.Conn.put_resp_header(
        conn,
        "location",
        "https://other-cdn.example/part-#{request_number}"
      )
      |> Plug.Conn.resp(302, "redirect")
    end)

    destination = temporary_destination("redirect")
    options = Keyword.put(opts, :req_options, plug: {Req.Test, AppleMusicFeed.DownloadRedirect})

    assert {:error, :too_many_redirects} =
             AppleMusicFeed.download_part(
               "https://media-feed.cdn-apple.com/part.parquet?accessKey=signed-key",
               destination,
               options
             )

    assert Agent.get(count, & &1) == 6
    refute File.exists?(destination)
  end

  test "download rejects insecure export locations" do
    destination = temporary_destination("insecure")

    assert {:error, {:download_error, :invalid_export_location}} =
             AppleMusicFeed.download_part("http://cdn.example/part.parquet", destination)

    refute File.exists?(destination)
  end

  defp temporary_destination(name) do
    Path.join(
      System.tmp_dir!(),
      "apple-music-feed-#{name}-#{System.unique_integer([:positive])}.parquet"
    )
  end

  defp json(conn, body) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.resp(200, Jason.encode!(body))
  end
end
