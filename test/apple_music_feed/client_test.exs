defmodule AppleMusicFeed.ClientTest do
  @moduledoc """
  Tests for AppleMusicFeed.Client module using Bypass for HTTP mocking.
  """

  use ExUnit.Case, async: false

  alias AppleMusicFeed.Client

  setup do
    bypass = Bypass.open()
    private_key = AppleMusicFeed.TestKey.generate_private_key()

    # Configure the application env for the test
    original_env = Application.get_all_env(:apple_music_feed)

    Application.put_all_env(
      apple_music_feed: [
        team_id: "TEAMID1234",
        key_id: "KEYID56789",
        private_key: private_key,
        base_url: "http://localhost:#{bypass.port}",
        storefront: "us"
      ]
    )

    # Ensure TokenCache is running (may already be started by Application)
    _ = Process.whereis(AppleMusicFeed.TokenCache) || start_supervised!(AppleMusicFeed.TokenCache)

    on_exit(fn ->
      # Restore original env
      Application.put_all_env(apple_music_feed: original_env)
    end)

    {:ok, %{bypass: bypass}}
  end

  describe "get/2" do
    test "successfully makes authenticated request", %{bypass: bypass} do
      Bypass.expect(bypass, fn conn ->
        assert conn.method == "GET"
        assert conn.request_path == "/v1/catalog/us/charts"

        # Check authorization header exists
        headers = Enum.map(conn.req_headers, fn {k, _} -> k end)
        assert "authorization" in headers

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"results" => %{"songs" => []}}))
      end)

      assert {:ok, body} = Client.get("/v1/catalog/us/charts", [])
      assert Jason.decode!(body)["results"]["songs"] == []
    end

    test "handles error response", %{bypass: bypass} do
      Bypass.expect(bypass, fn conn ->
        Plug.Conn.resp(
          conn,
          404,
          Jason.encode!(%{
            "error" => "Not Found",
            "message" => "Resource not found"
          })
        )
      end)

      assert {:error, %AppleMusicFeed.Error{status: 404}} =
               Client.get("/v1/catalog/us/invalid", [])
    end
  end
end
