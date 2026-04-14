defmodule AppleMusicFeed.TokenCacheTest do
  @moduledoc """
  Tests for AppleMusicFeed.TokenCache GenServer.
  """

  use ExUnit.Case, async: false

  alias AppleMusicFeed.TokenCache

  setup do
    # Configure the application env for the test
    private_key = AppleMusicFeed.TestKey.generate_private_key()

    original_env = Application.get_all_env(:apple_music_feed)

    Application.put_all_env(
      apple_music_feed: [
        team_id: "TEAMID1234",
        key_id: "KEYID56789",
        private_key: private_key
      ]
    )

    # Ensure TokenCache is running (may already be started by Application)
    _ = Process.whereis(AppleMusicFeed.TokenCache) || start_supervised!(AppleMusicFeed.TokenCache)

    on_exit(fn ->
      # Restore original env
      Application.put_all_env(apple_music_feed: original_env)
    end)

    :ok
  end

  describe "fetch/0" do
    test "generates new token on first call" do
      assert {:ok, token1} = TokenCache.fetch()
      assert is_binary(token1)

      # Verify it's a valid JWT (has 3 parts)
      assert String.split(token1, ".") |> length() == 3
    end

    test "returns cached token on subsequent calls" do
      assert {:ok, token1} = TokenCache.fetch()
      assert {:ok, token2} = TokenCache.fetch()

      assert token1 == token2
    end
  end

  describe "clear/0" do
    test "clears cache so next fetch generates new token" do
      assert {:ok, token1} = TokenCache.fetch()
      :ok = TokenCache.clear()
      assert {:ok, token2} = TokenCache.fetch()

      # Tokens should be different (different timestamps)
      assert token1 != token2
    end
  end
end
