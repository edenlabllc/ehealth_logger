if Code.ensure_loaded?(Ecto) do
  defmodule EhealthLogger.Ecto do
    @moduledoc """
    Logs Ecto queries from their telemetry events (see `EhealthLogger.TelemetryHandler`).

    The query is the log message, and the `query` metadata holds:

      * `params` - query parameters as strings, `Date`s and `NaiveDateTime`s;
      * `execution_time_μs` - time spent executing the query;
      * `decode_time_μs` - time spent decoding the result (0 if unknown);
      * `queue_time_μs` - time spent waiting for a connection (0 if unknown);
      * `latency_μs` - the sum of the three.

    Queries listed in the `:ignoring_queries` config are not logged:

        config :ehealth_logger, ignoring_queries: ~w(begin commit rollback)
    """
    require Logger

    @default_ignoring_queries ~w(begin commit rollback)

    @doc """
    Logs the query at debug level. Returns the logged metadata, or `metadata` when the query is ignored.
    """
    @spec log(measurements :: map(), metadata :: map()) :: map() | keyword()
    def log(measurements, %{query: query} = metadata) do
      if ignored?(query) do
        metadata
      else
        log_metadata = build_metadata(measurements, metadata)
        # Unlike Logger.log/3 with a variable level, this call is removed at compile time when debug logs are purged
        Logger.debug(query, log_metadata)
        log_metadata
      end
    end

    @doc """
    Logs the query at `level`. Returns the logged metadata, or `metadata` when the query is ignored.
    """
    @spec log(measurements :: map(), metadata :: map(), level :: Logger.level()) :: map() | keyword()
    def log(measurements, %{query: query} = metadata, level) do
      if ignored?(query) do
        metadata
      else
        log_metadata = build_metadata(measurements, metadata)
        Logger.log(level, query, log_metadata)
        log_metadata
      end
    end

    defp ignored?(query) do
      query in Application.get_env(:ehealth_logger, :ignoring_queries, @default_ignoring_queries)
    end

    defp build_metadata(measurements, %{params: params}) do
      query_time = microseconds(measurements, :query_time)
      decode_time = microseconds(measurements, :decode_time)
      queue_time = microseconds(measurements, :queue_time)

      [
        query: %{
          params: Enum.map(params, &format_param/1),
          execution_time_μs: query_time,
          decode_time_μs: decode_time,
          queue_time_μs: queue_time,
          latency_μs: query_time + decode_time + queue_time
        }
      ]
    end

    defp microseconds(measurements, key) do
      case Map.get(measurements, key) do
        nil -> 0
        time -> System.convert_time_unit(time, :native, :microsecond)
      end
    end

    defp format_param({{_, _, _} = date, {h, m, s, _}}), do: NaiveDateTime.from_erl!({date, {h, m, s}})
    defp format_param({_, _, _} = date), do: Date.from_erl!(date)
    defp format_param(value) when is_list(value), do: Enum.map(value, &format_param/1)

    defp format_param(value) do
      if is_binary(value) and String.valid?(value) do
        value
      else
        case Ecto.UUID.load(value) do
          {:ok, uuid} -> uuid
          :error -> inspect(value)
        end
      end
    end
  end
end
