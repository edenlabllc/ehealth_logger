defmodule EhealthLogger.TelemetryHandlerTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  @moduletag :capture_log

  defmodule RepoLogger do
    use EhealthLogger.TelemetryHandler, prefix: :my_app
  end

  defmodule ReadRepoLogger do
    use EhealthLogger.TelemetryHandler, prefix: :my_app, repo: :read_repo
  end

  @metadata %{query: "SELECT * FROM patients", params: []}

  test "logs queries of the configured repo at info level" do
    {result, log} = with_log(fn -> RepoLogger.handle_event([:my_app, :repo, :query], %{}, @metadata, nil) end)

    assert log =~ "[info] SELECT * FROM patients"
    assert [query: %{params: []}] = result
    assert [query: _] = ReadRepoLogger.handle_event([:my_app, :read_repo, :query], %{}, @metadata, nil)
  end

  test "handles only the query event of the configured repo" do
    assert_raise FunctionClauseError, fn ->
      ReadRepoLogger.handle_event([:my_app, :repo, :query], %{}, @metadata, nil)
    end
  end

  test "leaves the logger metadata of the process that runs the query as it is" do
    Logger.metadata(request_id: "req-1")

    task_metadata =
      fn ->
        RepoLogger.handle_event([:my_app, :repo, :query], %{}, @metadata, nil)
        Logger.metadata()
      end
      |> Task.async()
      |> Task.await()

    assert task_metadata == []
    assert Logger.metadata() == [request_id: "req-1"]
  end
end
