defmodule EhealthLogger.Oban.TelemetryHandlerTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  @moduletag :capture_log

  test "logs job exceptions at their kind level" do
    metadata = %{kind: :error, reason: %RuntimeError{message: "boom"}, stacktrace: []}

    {result, log} =
      with_log(fn ->
        EhealthLogger.Oban.TelemetryHandler.handle_event([:oban, :job, :exception], %{duration: 1}, metadata, nil)
      end)

    assert result == :ok
    assert log =~ ~s([error] %RuntimeError{message: "boom"}, [])
  end
end
