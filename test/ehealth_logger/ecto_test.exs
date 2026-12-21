defmodule EhealthLogger.EctoTest do
  # Not async: tests change the :ignoring_queries config and check that nothing is logged
  use ExUnit.Case

  import ExUnit.CaptureLog

  @moduletag :capture_log

  @uuid "a3bb189e-8bf9-3888-9912-ace4e6543002"

  test "log/3 logs the query at the given level with its timings" do
    measurements = %{
      query_time: System.convert_time_unit(1500, :microsecond, :native),
      decode_time: System.convert_time_unit(200, :microsecond, :native),
      queue_time: nil
    }

    metadata = %{query: "SELECT * FROM patients WHERE id = $1", params: [1]}

    {result, log} = with_log(fn -> EhealthLogger.Ecto.log(measurements, metadata, :info) end)

    assert log =~ "[info] SELECT * FROM patients WHERE id = $1"

    assert result == [
             query: %{params: ["1"], execution_time_μs: 1500, decode_time_μs: 200, queue_time_μs: 0, latency_μs: 1700}
           ]
  end

  test "log/2 logs the query at debug level" do
    {result, log} = with_log(fn -> EhealthLogger.Ecto.log(%{}, %{query: "SELECT 1", params: []}) end)

    assert log =~ "[debug] SELECT 1"
    assert result == [query: %{params: [], execution_time_μs: 0, decode_time_μs: 0, queue_time_μs: 0, latency_μs: 0}]
  end

  test "converts params to readable values" do
    params = [1, "text", nil, Ecto.UUID.dump!(@uuid), {2026, 12, 21}, {{2026, 12, 21}, {9, 5, 3, 0}}, [<<0xFF>>, true]]

    assert [query: %{params: logged}] = EhealthLogger.Ecto.log(%{}, %{query: "SELECT 1", params: params}, :info)
    assert logged == ["1", "text", "nil", @uuid, ~D[2026-12-21], ~N[2026-12-21 09:05:03], ["<<255>>", "true"]]
  end

  test "does not log transaction queries by default" do
    for query <- ~w(begin commit rollback) do
      metadata = %{query: query, params: []}

      assert with_log(fn -> EhealthLogger.Ecto.log(%{}, metadata, :info) end) == {metadata, ""}
      assert with_log(fn -> EhealthLogger.Ecto.log(%{}, metadata) end) == {metadata, ""}
    end
  end

  test "does not log the queries listed in the :ignoring_queries config" do
    Application.put_env(:ehealth_logger, :ignoring_queries, ["SELECT 1"])
    on_exit(fn -> Application.delete_env(:ehealth_logger, :ignoring_queries) end)

    metadata = %{query: "SELECT 1", params: []}

    assert EhealthLogger.Ecto.log(%{}, metadata, :info) == metadata
    assert [query: _] = EhealthLogger.Ecto.log(%{}, %{query: "begin", params: []}, :info)
  end
end
