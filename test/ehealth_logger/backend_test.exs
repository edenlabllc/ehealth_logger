defmodule EhealthLogger.BackendTest do
  use ExUnit.Case, async: true

  alias EhealthLogger.Backend

  @ts {{2026, 12, 21}, {9, 5, 3, 7}}

  setup do
    {:ok, device} = StringIO.open("")
    %{device: device}
  end

  test "starts from the :ehealth_logger, :backend config and ignores a missing device" do
    on_exit(fn -> Application.delete_env(:ehealth_logger, :backend) end)

    Application.put_env(:ehealth_logger, :backend, metadata: :all, level: :info)
    assert {:ok, %Backend{device: :user, metadata: :all, level: :info}} = Backend.init(Backend)

    Application.put_env(:ehealth_logger, :backend, device: :no_such_device)
    assert {:error, :ignore} = Backend.init(Backend)
  end

  test "writes each event as one JSON line", %{device: device} do
    device
    |> init_backend(metadata: [:request_id])
    |> log(:info, ["hel", "lo"], request_id: "req-1", user_id: 42)
    |> log(:error, "failed")
    |> flush()

    assert [
             %{"severity" => "INFO", "log" => "hello", "time" => "2026-12-21T09:05:03.007Z", "request_id" => "req-1"} =
               first,
             %{"severity" => "ERROR", "log" => "failed"}
           ] = lines(device)

    refute Map.has_key?(first, "user_id")
  end

  test "drops events below the configured level", %{device: device} do
    device
    |> init_backend(level: :info)
    |> log(:debug, "hidden")
    |> log(:error, "shown")
    |> flush()

    assert [%{"log" => "shown"}] = lines(device)
  end

  test "buffers events while the device is busy", %{device: device} do
    state = device |> init_backend() |> log(:info, "first") |> log(:info, "second") |> log(:info, "third")
    assert state.buffer_size == 2

    flush(state)
    assert device |> lines() |> Enum.map(& &1["log"]) == ["first", "second", "third"]
  end

  test "waits for the device once the buffer is full", %{device: device} do
    state = device |> init_backend(max_buffer: 1) |> log(:info, "first") |> log(:info, "second")
    assert state.buffer_size == 1

    state = log(state, :info, "third")
    assert state.buffer_size == 0

    flush(state)
    assert device |> lines() |> Enum.map(& &1["log"]) == ["first", "second", "third"]
  end

  test "applies options sent by Logger.configure_backend/2", %{device: device} do
    on_exit(fn -> Application.delete_env(:ehealth_logger, :backend) end)

    state = init_backend(device)
    assert {:ok, :ok, state} = Backend.handle_call({:configure, [device: device, level: :error]}, state)

    state |> log(:info, "hidden") |> log(:error, "shown") |> flush()
    assert [%{"log" => "shown"}] = lines(device)
  end

  defp init_backend(device, opts \\ []) do
    {:ok, state} = Backend.init({Backend, Keyword.put(opts, :device, device)})
    state
  end

  defp log(state, level, msg, md \\ []) do
    {:ok, state} = Backend.handle_event({level, self(), {Logger, msg, @ts, md}}, state)
    state
  end

  defp flush(state) do
    {:ok, state} = Backend.handle_event(:flush, state)
    state
  end

  defp lines(device) do
    {_input, output} = StringIO.contents(device)

    output
    |> String.split("\n", trim: true)
    |> Enum.map(&Jason.decode!/1)
  end
end
