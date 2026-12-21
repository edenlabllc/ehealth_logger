if Code.ensure_loaded?(Ecto) do
  defmodule EhealthLogger.TelemetryHandler do
    @moduledoc """
    Defines a telemetry handler that logs the queries of an Ecto repo at info level with `EhealthLogger.Ecto`:

        defmodule MyApp.EctoLogger do
          use EhealthLogger.TelemetryHandler, prefix: :my_app, repo: :repo
        end

        :telemetry.attach("ecto-logger", [:my_app, :repo, :query], &MyApp.EctoLogger.handle_event/4, nil)

    Options:

      * `:prefix` - first element of the repo's telemetry event name;
      * `:repo` - second element of the repo's telemetry event name. Defaults to `:repo`.
    """
    defmacro __using__(opts) do
      quote do
        @prefix Keyword.get(unquote(opts), :prefix)
        @repo Keyword.get(unquote(opts), :repo, :repo)

        def handle_event([@prefix, @repo, :query], measurements, metadata, _config) do
          EhealthLogger.Ecto.log(measurements, metadata, :info)
        end
      end
    end
  end
end
