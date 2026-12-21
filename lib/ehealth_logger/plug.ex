if Code.ensure_loaded?(Plug) do
  defmodule EhealthLogger.Plug do
    @moduledoc """
    Logs each request when its response is sent:

        plug EhealthLogger.Plug

    The log message is empty, and the metadata is built by `EhealthLogger.Plug.MetadataFormatter`.

    Options:

      * `:log` - log level. Defaults to `:info`;
      * `:exclude_routes` - regexes of request paths to log as `/[HIDDEN]`. Defaults to `[]`;
      * `:include_variables` - names of the GraphQL variables to log. Defaults to `["id"]`;
      * `:version_header` - request header with the API version requested by the client. Defaults to `"x-api-version"`;
      * `:metadata_formatter` - module whose `build_metadata/5` builds the metadata.
        Defaults to `EhealthLogger.Plug.MetadataFormatter`.
    """
    @behaviour Plug

    require Logger

    alias EhealthLogger.Plug.MetadataFormatter

    @impl true
    def init(opts) do
      {
        Keyword.get(opts, :log, :info),
        Keyword.get(opts, :metadata_formatter, MetadataFormatter),
        Keyword.get(opts, :exclude_routes, []),
        Keyword.get(opts, :include_variables, ["id"]),
        Keyword.get(opts, :version_header, "x-api-version")
      }
    end

    @impl true
    def call(conn, {level, metadata_formatter, exclude_routes, include_variables, version_header}) do
      start = System.monotonic_time()

      Plug.Conn.register_before_send(conn, fn conn ->
        latency = System.monotonic_time() - start
        metadata = metadata_formatter.build_metadata(conn, latency, exclude_routes, include_variables, version_header)
        Logger.log(level, "", metadata)
        conn
      end)
    end
  end
end
