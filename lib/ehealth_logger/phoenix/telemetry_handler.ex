defmodule EhealthLogger.Phoenix.TelemetryHandler do
  @moduledoc """
  Logs the errors that Phoenix renders, with sensitive request headers filtered out:

      :telemetry.attach(
        "phoenix-error-logger",
        [:phoenix, :error_rendered],
        &EhealthLogger.Phoenix.TelemetryHandler.handle_event/4,
        nil
      )

  The filtered headers can be changed with:

      config :ehealth_logger, filter_headers: ["authorization", "cookie"]
  """
  require Logger

  @default_sensitive_headers [
    "authorization",
    "api-key",
    "x-custom-psk",
    "x-consumer-metadata",
    "cookie",
    "set-cookie",
    "x-consumer-id"
  ]

  def handle_event(_event, _measurements, %{log: false}, _config), do: :ok

  def handle_event(
        [:phoenix, :error_rendered],
        _measurements,
        %{reason: reason, stacktrace: stacktrace, kind: level},
        _config
      ) do
    reason = filter_sensitive_headers(reason)
    Logger.log(level, "#{inspect(reason)}, #{inspect(stacktrace)}")
    :ok
  end

  defp filter_sensitive_headers(%_{conn: conn} = reason), do: %{reason | conn: filter_conn_headers(conn)}
  defp filter_sensitive_headers(reason), do: reason

  defp filter_conn_headers(conn) do
    sensitive_headers = Application.get_env(:ehealth_logger, :filter_headers, @default_sensitive_headers)

    req_headers =
      Enum.map(conn.req_headers, fn {name, value} ->
        if String.downcase(name) in sensitive_headers, do: {name, "[FILTERED]"}, else: {name, value}
      end)

    %{conn | req_headers: req_headers}
  end
end
