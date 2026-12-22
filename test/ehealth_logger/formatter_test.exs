defmodule EhealthLogger.FormatterTest do
  use ExUnit.Case, async: true

  alias EhealthLogger.Formatter

  @ts {{2026, 12, 21}, {9, 5, 3, 7}}

  defp format(level, msg, md, md_keys) do
    level
    |> Formatter.format_event(msg, @ts, md, md_keys)
    |> Jason.encode!()
    |> Jason.decode!()
  end

  test "writes time, severity and message" do
    assert %{"time" => "2026-12-21T09:05:03.007Z", "severity" => "INFO", "log" => "hello world"} =
             format(:info, ["hello", ?\s, "world"], [], [])
  end

  test "maps levels to Google Cloud severities" do
    for {level, severity} <- [debug: "DEBUG", info: "INFO", warn: "WARNING", error: "ERROR", notice: "DEFAULT"] do
      assert %{"severity" => ^severity} = format(level, "", [], [])
    end
  end

  test "logs only the configured metadata keys" do
    decoded = format(:info, "", [request_id: "req-1", user_id: 42], [:request_id, :missing])

    assert decoded["request_id"] == "req-1"
    refute Map.has_key?(decoded, "user_id")
    refute Map.has_key?(decoded, "missing")
  end

  test "logs all metadata except process and call site keys with :all" do
    md = [
      request_id: "req-1",
      pid: self(),
      gl: self(),
      file: "lib/my_app/worker.ex",
      line: 12,
      function: "run/1",
      module: MyApp.Worker,
      application: :my_app,
      mfa: {MyApp.Worker, :run, 1},
      ansi_color: :yellow,
      time: 1_766_300_000_000_000
    ]

    decoded = format(:info, "", md, :all)

    assert decoded |> Map.keys() |> Enum.sort() == ~w(log request_id severity sourceLocation time)
    assert decoded["time"] == "2026-12-21T09:05:03.007Z"
  end

  test "adds sourceLocation from the call site metadata" do
    md = [file: "lib/my_app/worker.ex", line: 12, function: "run/1", module: MyApp.Worker]

    assert format(:info, "", md, [])["sourceLocation"] == %{
             "file" => "lib/my_app/worker.ex",
             "line" => 12,
             "function" => "Elixir.MyApp.Worker.run/1"
           }
  end

  test "adds error details for crashed processes" do
    md = [crash_reason: {%RuntimeError{message: "boom"}, []}, initial_call: {MyApp.Worker, :init, 1}]

    decoded = format(:error, "process crashed", md, :all)

    assert decoded["error"]["initial_call"] == "Elixir.MyApp.Worker.init/1"
    assert decoded["error"]["reason"] =~ "** (RuntimeError) boom"
    refute Map.has_key?(decoded, "crash_reason")
    refute Map.has_key?(decoded, "initial_call")

    error = format(:error, "", [crash_reason: {:throw, :oops}], [])["error"]
    assert Map.fetch(error, "initial_call") == {:ok, nil}
    assert error["reason"] =~ "** (throw) :oops"

    assert format(:error, "", [crash_reason: {:exit, :killed}], [])["error"]["reason"] =~ "** (exit) killed"
    assert format(:error, "", [crash_reason: {:badarg, []}], [])["error"]["reason"] =~ "** (ArgumentError)"
  end

  test "adds sourceLocation without call site metadata" do
    assert format(:info, "", [], [])["sourceLocation"] == %{"file" => nil, "line" => 0, "function" => nil}
    assert format(:info, "", [function: "run/1"], [])["sourceLocation"]["function"] == "run/1"
  end

  test "makes metadata values safe to encode" do
    decoded = format(:info, "", [peer: {127, 0, 0, 1}, owner: self(), raw: <<0xFF>>], :all)

    assert decoded["peer"] == [127, 0, 0, 1]
    assert decoded["owner"] == inspect(self())
    assert decoded["raw"] == "<<255>>"
  end
end
