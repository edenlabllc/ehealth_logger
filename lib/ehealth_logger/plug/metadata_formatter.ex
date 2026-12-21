if Code.ensure_loaded?(Plug) do
  defmodule EhealthLogger.Plug.MetadataFormatter do
    @moduledoc """
    Builds the request metadata of `EhealthLogger.Plug` in the format that Google Cloud Logging supports natively:

      * `httpRequest` - see [LogEntry#HttpRequest](https://cloud.google.com/logging/docs/reference/v2/rest/v2/LogEntry#HttpRequest);
      * `client.api_version` - API version requested by the client;
      * `phoenix.controller` and `phoenix.action` - Phoenix controller and action that processed the request;
      * `absinthe` - name and included variables of each executed GraphQL operation;
      * `node.hostname` - node hostname;
      * `node.vm_pid` - OS process id of the Erlang VM.
    """
    import Jason.Helpers, only: [json_map: 1]

    @doc false
    def build_metadata(conn, latency, exclude_routes, include_variables, client_version_header) do
      request_metadata(conn, latency, exclude_routes) ++
        client_metadata(conn, client_version_header) ++
        phoenix_metadata(conn) ++
        absinthe_metadata(conn, include_variables) ++
        node_metadata()
    end

    defp request_metadata(conn, latency, exclude_routes) do
      latency_seconds = native_to_seconds(latency)

      [
        httpRequest:
          json_map(
            requestMethod: conn.method,
            requestUrl: request_url(conn, exclude_routes),
            status: conn.status,
            userAgent: get_header(conn, "user-agent"),
            remoteIp: remote_ip(conn),
            referer: get_header(conn, "referer"),
            latency: latency_seconds
          )
      ]
    end

    defp native_to_seconds(nil), do: nil
    defp native_to_seconds(native), do: System.convert_time_unit(native, :native, :nanosecond) / 1_000_000_000

    defp request_url(%{request_path: "/"} = conn, _exclude_routes), do: "#{conn.scheme}://#{conn.host}/"

    defp request_url(conn, exclude_routes) do
      path = if excluded?(conn.request_path, exclude_routes), do: "/[HIDDEN]", else: conn.request_path
      "#{conn.scheme}://#{Path.join(conn.host, path)}"
    end

    defp excluded?(path, exclude_routes), do: Enum.any?(exclude_routes, &Regex.match?(&1, path))

    defp remote_ip(conn) do
      get_header(conn, "x-forwarded-for") || to_string(:inet_parse.ntoa(conn.remote_ip))
    end

    defp client_metadata(conn, client_version_header) do
      if api_version = get_header(conn, client_version_header) do
        [client: json_map(api_version: api_version)]
      else
        []
      end
    end

    defp phoenix_metadata(%{private: %{phoenix_controller: controller, phoenix_action: action}}) do
      [phoenix: json_map(controller: controller, action: action)]
    end

    defp phoenix_metadata(_conn), do: []

    if Code.ensure_loaded?(Absinthe) do
      alias EhealthLogger.Absinthe.Metadata

      @absinthe_metadata_key Metadata.conn_key()

      defp absinthe_metadata(%{private: %{@absinthe_metadata_key => metadata}}, include_variables) do
        [absinthe: Metadata.filter_variables(metadata, include_variables)]
      end
    end

    defp absinthe_metadata(_conn, _include_variables), do: []

    defp node_metadata do
      {:ok, hostname} = :inet.gethostname()

      vm_pid =
        case Integer.parse(System.pid()) do
          {pid, _rest} -> pid
          :error -> nil
        end

      [node: json_map(hostname: to_string(hostname), vm_pid: vm_pid)]
    end

    defp get_header(conn, header) do
      case Plug.Conn.get_req_header(conn, header) do
        [] -> nil
        [value | _] -> value
      end
    end
  end
end
