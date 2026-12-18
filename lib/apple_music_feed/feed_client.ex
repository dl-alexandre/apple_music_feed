defmodule AppleMusicFeed.FeedClient do
  @moduledoc false

  alias AppleMusicFeed.{Config, Error, Token, TokenCache}

  @config_keys [
    :team_id,
    :key_id,
    :private_key,
    :private_key_path,
    :base_url,
    :feed_base_url,
    :storefront,
    :token_ttl_seconds,
    :req_options
  ]

  @spec get(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def get(endpoint, opts \\ []) do
    {config_opts, request_opts} = Keyword.split(opts, @config_keys)
    config = Config.load(config_opts)

    with {:ok, token} <- fetch_access_token(config_opts) do
      req =
        Req.new(
          base_url: config.feed_base_url,
          headers: [
            {"accept", "application/json"},
            {"authorization", "Bearer #{token}"}
          ]
        )
        |> Req.merge(config.req_options)

      req
      |> Req.get(url: endpoint, redirect: false, params: request_opts[:params] || %{})
      |> normalize()
    end
  end

  @spec download(String.t(), Path.t(), keyword()) :: {:ok, Path.t()} | {:error, term()}
  def download(url, destination, opts) do
    config = Config.load(opts)
    temp_path = temporary_path(destination)

    case File.open(temp_path, [:write, :binary, :exclusive]) do
      {:ok, file} ->
        try do
          options = safe_download_options(config.req_options)

          with :ok <- stream_part(file, url, options) do
            case File.rename(temp_path, destination) do
              :ok -> {:ok, destination}
              {:error, reason} -> {:error, {:file_error, reason}}
            end
          end
        after
          File.rm(temp_path)
        end

      {:error, reason} ->
        {:error, {:file_error, reason}}
    end
  end

  defp stream_part(file, url, options) do
    download_redirects(url, IO.binstream(file, :line), options, 0)
  rescue
    error in File.Error -> {:error, {:file_error, error.reason}}
  after
    File.close(file)
  end

  defp download_redirects(url, stream, req_options, redirects) do
    with :ok <- validate_export_url(url),
         {:ok, response} <- request_download(url, stream, req_options) do
      cond do
        response.status == 200 ->
          :ok

        response.status in [301, 302, 303, 307, 308] ->
          follow_redirect(response, url, stream, req_options, redirects)

        true ->
          {:error, Error.from_http(response.status, nil)}
      end
    else
      {:error, %Error{} = error} -> {:error, error}
      {:error, reason} -> {:error, {:download_error, reason}}
    end
  end

  defp follow_redirect(response, url, stream, req_options, redirects) do
    cond do
      redirects >= 5 ->
        {:error, :too_many_redirects}

      location = response.headers |> Map.get("location", []) |> List.first() ->
        case URI.new(location) do
          {:ok, uri} ->
            next_url = URI.merge(url, uri) |> URI.to_string()
            download_redirects(next_url, stream, req_options, redirects + 1)

          {:error, _} ->
            {:error, {:download_error, :invalid_export_location}}
        end

      true ->
        {:error, :missing_redirect_location}
    end
  end

  defp request_download(url, stream, req_options) do
    Req.get(
      url,
      Keyword.merge(req_options,
        headers: [],
        auth: nil,
        redirect: false,
        max_redirects: 0,
        retry: false,
        compressed: false,
        into: stream
      )
    )
  end

  defp validate_export_url(url) when is_binary(url) do
    case URI.new(url) do
      {:ok, %URI{scheme: "https", host: host, userinfo: nil, fragment: nil, port: 443}}
      when is_binary(host) and host != "" ->
        :ok

      _ ->
        {:error, :invalid_export_location}
    end
  end

  defp validate_export_url(_), do: {:error, :invalid_export_location}

  defp safe_download_options(req_options) do
    Keyword.take(req_options, [:plug, :pool_timeout, :receive_timeout])
  end

  defp temporary_path(destination) do
    suffix = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
    Path.join(Path.dirname(destination), ".#{Path.basename(destination)}.#{suffix}.part")
  end

  defp fetch_access_token([]), do: TokenCache.fetch()
  defp fetch_access_token(config_opts), do: Token.access_token(config_opts)

  defp normalize({:ok, %Req.Response{status: status, body: body}}) when status in 200..299 do
    {:ok, body || %{}}
  end

  defp normalize({:ok, %Req.Response{status: status, body: body}}) do
    {:error, Error.from_http(status, body)}
  end

  defp normalize({:error, reason}) do
    {:error, {:transport_error, reason}}
  end
end
