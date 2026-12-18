defmodule AppleMusicFeed.LegacyCatalogTest do
  use ExUnit.Case, async: true

  alias AppleMusicFeed.TestKey

  test "legacy personalized recommendations keep the old catalog base_url and user-token header" do
    bypass = Bypass.open()

    opts = [
      team_id: "TEAMID1234",
      key_id: "KEYID56789",
      private_key: TestKey.generate_private_key(),
      base_url: "http://localhost:#{bypass.port}",
      feed_base_url: "http://localhost:#{bypass.port}/media",
      user_token: "music-user-token",
      req_options: [retry: false]
    ]

    Bypass.expect_once(bypass, "GET", "/v1/me/recommendations", fn conn ->
      assert ["music-user-token"] = Plug.Conn.get_req_header(conn, "music-user-token")
      assert [developer_token] = Plug.Conn.get_req_header(conn, "authorization")
      assert String.starts_with?(developer_token, "Bearer ")

      query = Plug.Conn.fetch_query_params(conn).query_params
      assert query["limit"] == "10"

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
    end)

    recommendations = Function.capture(AppleMusicFeed, :get_recommendations, 1)
    assert {:ok, %{"data" => []}} = recommendations.(Keyword.put(opts, :limit, 10))
  end
end
