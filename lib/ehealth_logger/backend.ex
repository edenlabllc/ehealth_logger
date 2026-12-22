defmodule EhealthLogger.Backend do
  @moduledoc """
  Console back-end for Elixir Logger that writes events formatted by `EhealthLogger.Formatter`
  as JSON, one event per line.

  ## Configuration

      config :logger, backends: [EhealthLogger.Backend]

      config :ehealth_logger, :backend, metadata: :all

  Options:

    * `:metadata` - metadata keys to log, or `:all`. Defaults to `[]`;
    * `:level` - minimum level to log. Defaults to `nil` (every level allowed by `Logger`);
    * `:device` - IO device to write to. Defaults to `:user`;
    * `:max_buffer` - number of events buffered while waiting for the device. Defaults to `32`.
  """
  @behaviour :gen_event

  alias EhealthLogger.Formatter

  defstruct metadata: nil,
            level: nil,
            device: nil,
            max_buffer: nil,
            buffer_size: 0,
            buffer: [],
            ref: nil,
            output: nil

  @impl true
  def init(__MODULE__) do
    config = get_env()

    if Process.whereis(Keyword.get(config, :device, :user)) do
      {:ok, configure(%__MODULE__{}, config)}
    else
      {:error, :ignore}
    end
  end

  def init({__MODULE__, opts}) when is_list(opts) do
    {:ok, configure(%__MODULE__{}, Keyword.merge(get_env(), opts))}
  end

  @impl true
  def handle_call({:configure, opts}, state) do
    config = Keyword.merge(get_env(), opts)
    put_env(config)

    {:ok, :ok, configure(state, config)}
  end

  @impl true
  def handle_event({level, _gl, {Logger, msg, ts, md}}, state) do
    %{level: log_level, ref: ref, buffer_size: buffer_size, max_buffer: max_buffer} = state

    cond do
      not meet_level?(level, log_level) ->
        {:ok, state}

      is_nil(ref) ->
        {:ok, log_event(level, msg, ts, md, state)}

      buffer_size < max_buffer ->
        {:ok, buffer_event(level, msg, ts, md, state)}

      buffer_size === max_buffer ->
        state = buffer_event(level, msg, ts, md, state)
        {:ok, await_io(state)}
    end
  end

  def handle_event(:flush, state), do: {:ok, flush(state)}
  def handle_event(_event, state), do: {:ok, state}

  @impl true
  def handle_info({:io_reply, ref, msg}, %{ref: ref} = state), do: {:ok, handle_io_reply(msg, state)}

  def handle_info({:DOWN, ref, _, pid, reason}, %{ref: ref}) do
    raise "device #{inspect(pid)} exited: " <> Exception.format_exit(reason)
  end

  def handle_info(_msg, state), do: {:ok, state}

  @impl true
  def code_change(_old_vsn, state, _extra), do: {:ok, state}

  @impl true
  def terminate(_reason, _state), do: :ok

  # Logger may start the back-end before the application configuration is loaded,
  # so defaults are used here and the back-end is expected to be reconfigured later.
  defp get_env, do: Application.get_env(:ehealth_logger, :backend, [])

  defp put_env(env), do: Application.put_env(:ehealth_logger, :backend, env)

  defp meet_level?(_level, nil), do: true
  defp meet_level?(level, min), do: Logger.compare_levels(level, min) != :lt

  defp configure(state, config) do
    %{
      state
      | metadata: Keyword.get(config, :metadata, []),
        level: Keyword.get(config, :level),
        device: Keyword.get(config, :device, :user),
        max_buffer: Keyword.get(config, :max_buffer, 32)
    }
  end

  defp log_event(level, msg, ts, md, %{device: device} = state) do
    output = format_event(level, msg, ts, md, state)
    %{state | ref: async_io(device, output), output: output}
  end

  defp buffer_event(level, msg, ts, md, state) do
    %{buffer: buffer, buffer_size: buffer_size} = state
    buffer = [buffer | format_event(level, msg, ts, md, state)]
    %{state | buffer: buffer, buffer_size: buffer_size + 1}
  end

  defp async_io(name, output) when is_atom(name) do
    case Process.whereis(name) do
      device when is_pid(device) ->
        async_io(device, output)

      nil ->
        raise "no device registered with the name #{inspect(name)}"
    end
  end

  defp async_io(device, output) when is_pid(device) do
    ref = Process.monitor(device)
    send(device, {:io_request, self(), ref, {:put_chars, :unicode, output}})
    ref
  end

  defp await_io(%{ref: nil} = state), do: state

  defp await_io(%{ref: ref} = state) do
    receive do
      {:io_reply, ^ref, :ok} ->
        handle_io_reply(:ok, state)

      {:io_reply, ^ref, error} ->
        error
        |> handle_io_reply(state)
        |> await_io()

      {:DOWN, ^ref, _, pid, reason} ->
        raise "device #{inspect(pid)} exited: " <> Exception.format_exit(reason)
    end
  end

  defp format_event(level, msg, ts, md, %{metadata: md_keys}) do
    event = Formatter.format_event(level, msg, ts, md, md_keys)
    [Jason.encode_to_iodata!(event), ?\n]
  end

  defp handle_io_reply(:ok, %{ref: ref} = state) do
    Process.demonitor(ref, [:flush])
    log_buffer(%{state | ref: nil, output: nil})
  end

  defp handle_io_reply({:error, {:put_chars, :unicode, _} = error}, state) do
    retry_log(error, state)
  end

  defp handle_io_reply({:error, :put_chars}, %{output: output} = state) do
    retry_log({:put_chars, :unicode, output}, state)
  end

  defp handle_io_reply({:error, error}, _) do
    raise "failure while logging console messages: " <> inspect(error)
  end

  defp log_buffer(%{buffer_size: 0, buffer: []} = state), do: state

  defp log_buffer(state) do
    %{device: device, buffer: buffer} = state
    %{state | ref: async_io(device, buffer), buffer: [], buffer_size: 0, output: buffer}
  end

  defp retry_log(error, %{device: device, ref: ref, output: dirty} = state) do
    Process.demonitor(ref, [:flush])

    case :unicode.characters_to_binary(dirty) do
      {_, good, bad} ->
        clean = [good | Logger.Formatter.prune(bad)]
        %{state | ref: async_io(device, clean), output: clean}

      _ ->
        # A well behaved IO device should not error on good data
        raise "failure while logging console messages: " <> inspect(error)
    end
  end

  defp flush(%{ref: nil} = state), do: state

  defp flush(state) do
    state
    |> await_io()
    |> flush()
  end
end
