defmodule AppleMusicFeed.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {AppleMusicFeed.TokenCache, []}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: AppleMusicFeed.Supervisor)
  end
end
