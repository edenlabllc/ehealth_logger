defmodule EhealthLogger.Phoenix.TelemetryHandlerTest do
  # Not async: tests change the :filter_headers config and check that nothing is logged
  use ExUnit.Case

  import ExUnit.CaptureLog

  alias EhealthLogger.Phoenix.TelemetryHandler

  @moduletag :capture_log

  @event [:phoenix, :error_rendered]

  defmodule RenderError do
    defexception [:conn, message: "render failed"]
  end

  defp error_metadata do
    conn = %{
      req_headers: [{"authorization", "Bearer secret"}, {"Cookie", "session=secret"}, {"accept", "application/json"}]
    }

    %{kind: :error, reason: %RenderError{conn: conn}, stacktrace: []}
  end

  test "logs the error at its kind level with sensitive request headers filtered" do
    {result, log} = with_log(fn -> TelemetryHandler.handle_event(@event, %{}, error_metadata(), nil) end)

    assert result == :ok
    assert log =~ "[error] %EhealthLogger.Phoenix.TelemetryHandlerTest.RenderError{"
    assert log =~ ~s({"authorization", "[FILTERED]"})
    assert log =~ ~s({"Cookie", "[FILTERED]"})
    assert log =~ ~s({"accept", "application/json"})
    refute log =~ "secret"
  end

  test "logs reasons without a conn as they are" do
    metadata = %{kind: :error, reason: %RuntimeError{message: "boom"}, stacktrace: []}
    assert {:ok, log} = with_log(fn -> TelemetryHandler.handle_event(@event, %{}, metadata, nil) end)
    assert log =~ ~s([error] %RuntimeError{message: "boom"}, [])

    metadata = %{kind: :error, reason: :timeout, stacktrace: []}
    assert {:ok, log} = with_log(fn -> TelemetryHandler.handle_event(@event, %{}, metadata, nil) end)
    assert log =~ "[error] :timeout, []"
  end

  test "filters the headers listed in the :filter_headers config" do
    Application.put_env(:ehealth_logger, :filter_headers, ["accept"])
    on_exit(fn -> Application.delete_env(:ehealth_logger, :filter_headers) end)

    {:ok, log} = with_log(fn -> TelemetryHandler.handle_event(@event, %{}, error_metadata(), nil) end)

    assert log =~ ~s({"accept", "[FILTERED]"})
    assert log =~ ~s({"authorization", "Bearer secret"})
  end

  test "does not log errors rendered with logging disabled" do
    metadata = Map.put(error_metadata(), :log, false)

    assert with_log(fn -> TelemetryHandler.handle_event(@event, %{}, metadata, nil) end) == {:ok, ""}
  end
end
