defmodule AppleMusicFeed.Client do
  @moduledoc """
  HTTP client for Apple Music Feed API.
  """

  alias AppleMusicFeed.{Config, Error, Token, TokenCache}

  @config_keys [
    :team_id,
    :key_id,
    :private_key,
    :private_key_path,
    :base_url,
    :storefront,
    :token_ttl_seconds,
    :req_options,
    :user_token
  ]

  @doc """
  Perform a signed GET request to the Apple Music Feed API.
  """
  @spec get(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def get(endpoint, opts \\ []) do
    {config_opts, request_opts} = Keyword.split(opts, @config_keys)
    config = Config.load(config_opts)

    with {:ok, token} <- fetch_access_token(config_opts) do
      req =
        Req.new(
          base_url: config.base_url,
          headers: [{"authorization", "Bearer #{token}"}]
        )
        |> Req.merge(config.req_options)

      req =
        case Keyword.get(config_opts, :user_token) do
          user_token when is_binary(user_token) and user_token != "" ->
            Req.Request.put_header(req, "music-user-token", user_token)

          _ ->
            req
        end

      req
      |> Req.get(url: endpoint, redirect: false, params: request_opts[:params] || %{})
      |> normalize()
    end
  end

  defp fetch_access_token([]), do: TokenCache.fetch()
  defp fetch_access_token(config_opts), do: Token.access_token(config_opts)

  defp normalize({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299 do
    {:ok, body || %{}}
  end

  defp normalize({:ok, %Req.Response{status: status, body: body}}) do
    {:error, Error.from_http(status, body)}
  end

  defp normalize({:error, reason}) do
    {:error, {:transport_error, reason}}
  end
end
