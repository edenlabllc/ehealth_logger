defmodule EhealthLogger.PlugTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Plug.Conn, only: [send_resp: 3]
  import Plug.Test, only: [conn: 2]

  @moduletag :capture_log

  defmodule RecordingFormatter do
    def build_metadata(conn, latency, exclude_routes, include_variables, client_version_header) do
      send(self(), {:build_metadata, conn.status, latency, exclude_routes, include_variables, client_version_header})
      [recorded: true]
    end
  end

  test "logs the request at info level when the response is sent" do
    opts = EhealthLogger.Plug.init(metadata_formatter: RecordingFormatter)

    {conn, log} = with_log(fn -> :get |> conn("/") |> EhealthLogger.Plug.call(opts) |> send_resp(200, "ok") end)

    assert conn.status == 200
    assert log =~ "[info]"
    assert_received {:build_metadata, 200, latency, [], ["id"], "x-api-version"}
    assert is_integer(latency) and latency >= 0
  end

  test "passes its options to the metadata formatter and logs at the configured level" do
    exclude_routes = [~r{^/internal}]

    opts =
      EhealthLogger.Plug.init(
        metadata_formatter: RecordingFormatter,
        log: :debug,
        exclude_routes: exclude_routes,
        include_variables: ["id", "name"],
        version_header: "x-version"
      )

    {_conn, log} = with_log(fn -> :get |> conn("/") |> EhealthLogger.Plug.call(opts) |> send_resp(201, "") end)

    assert log =~ "[debug]"
    assert_received {:build_metadata, 201, _latency, ^exclude_routes, ["id", "name"], "x-version"}
  end
end
