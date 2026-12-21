defmodule EhealthLogger.Oban.TelemetryHandler do
  @moduledoc """
  Logs the exceptions of Oban jobs:

      :telemetry.attach(
        "oban-error-logger",
        [:oban, :job, :exception],
        &EhealthLogger.Oban.TelemetryHandler.handle_event/4,
        nil
      )
  """
  require Logger

  def handle_event(
        [:oban, :job, :exception],
        _measurements,
        %{reason: reason, stacktrace: stacktrace, kind: level},
        _config
      ) do
    Logger.log(level, "#{inspect(reason)}, #{inspect(stacktrace)}")
    :ok
  end
end
