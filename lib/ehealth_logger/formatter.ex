defmodule EhealthLogger.Formatter do
  @moduledoc """
  Formats Logger events for `EhealthLogger.Backend` as
  [Google Cloud Logging entries](https://cloud.google.com/logging/docs/reference/v2/rest/v2/LogEntry).
  """
  import Jason.Helpers, only: [json_map: 1]

  alias EhealthLogger.JasonSafeFormatter

  # Metadata that is logged in its own fields, or that can not or should not be encoded to JSON
  @excluded_metadata_keys ~w(
    pid gl time file line function module application mfa
    initial_call crash_reason ansi_color report_cb
  )a

  @doc """
  Builds the map to encode to JSON for one Logger event, with the `md_keys` metadata (a list of keys, or `:all`).
  """
  def format_event(level, msg, ts, md, md_keys) do
    Map.merge(
      %{time: format_timestamp(ts), severity: severity(level), log: IO.iodata_to_binary(msg)},
      format_metadata(md, md_keys)
    )
  end

  defp severity(:debug), do: "DEBUG"
  defp severity(:info), do: "INFO"
  defp severity(:warn), do: "WARNING"
  defp severity(:error), do: "ERROR"
  defp severity(_level), do: "DEFAULT"

  # RFC3339 UTC "Zulu" format
  defp format_timestamp({date, time}) do
    IO.iodata_to_binary([Logger.Formatter.format_date(date), ?T, Logger.Formatter.format_time(time), ?Z])
  end

  defp format_metadata(md, md_keys) do
    md
    |> Keyword.drop(@excluded_metadata_keys)
    |> take_metadata(md_keys)
    |> maybe_put(:error, format_process_crash(md))
    |> maybe_put(:sourceLocation, format_source_location(md))
    |> JasonSafeFormatter.format()
  end

  defp take_metadata(md, :all), do: Map.new(md)

  defp take_metadata(md, keys) do
    for key <- keys, {:ok, value} <- [Keyword.fetch(md, key)], into: %{}, do: {key, value}
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp format_process_crash(md) do
    if crash_reason = Keyword.get(md, :crash_reason) do
      json_map(
        initial_call: format_initial_call(Keyword.get(md, :initial_call)),
        reason: format_crash_reason(crash_reason)
      )
    end
  end

  defp format_initial_call(nil), do: nil
  defp format_initial_call({module, function, arity}), do: format_function(module, function, arity)

  defp format_crash_reason({:throw, reason}), do: Exception.format(:throw, reason)
  defp format_crash_reason({:exit, reason}), do: Exception.format(:exit, reason)
  defp format_crash_reason({error, stacktrace}), do: Exception.format(:error, error, stacktrace)

  # https://cloud.google.com/logging/docs/reference/v2/rest/v2/LogEntry#LogEntrySourceLocation
  defp format_source_location(md) do
    json_map(
      file: Keyword.get(md, :file),
      line: Keyword.get(md, :line, 0),
      function: format_function(Keyword.get(md, :module), Keyword.get(md, :function))
    )
  end

  defp format_function(nil, function), do: function
  defp format_function(module, function), do: "#{module}.#{function}"
  defp format_function(module, function, arity), do: "#{module}.#{function}/#{arity}"
end
