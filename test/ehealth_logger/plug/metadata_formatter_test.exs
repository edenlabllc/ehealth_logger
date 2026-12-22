defmodule EhealthLogger.Plug.MetadataFormatterTest do
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_private: 3, put_req_header: 3]
  import Plug.Test, only: [conn: 2]

  alias EhealthLogger.Plug.MetadataFormatter

  test "builds httpRequest and client metadata from the request" do
    metadata =
      conn(:get, "/patients")
      |> put_req_header("user-agent", "test-agent")
      |> put_req_header("referer", "http://example.com/")
      |> put_req_header("x-forwarded-for", "10.0.0.1")
      |> put_req_header("x-api-version", "2.1")
      |> Map.put(:status, 200)
      |> build_metadata()

    assert metadata["httpRequest"] == %{
             "requestMethod" => "GET",
             "requestUrl" => "http://www.example.com/patients",
             "status" => 200,
             "userAgent" => "test-agent",
             "referer" => "http://example.com/",
             "remoteIp" => "10.0.0.1",
             "latency" => 1.5
           }

    assert metadata["client"] == %{"api_version" => "2.1"}
  end

  test "falls back to the peer address when headers are missing" do
    metadata = :get |> conn("/") |> build_metadata()

    assert %{
             "requestUrl" => "http://www.example.com/",
             "userAgent" => nil,
             "referer" => nil,
             "remoteIp" => "127.0.0.1"
           } = metadata["httpRequest"]

    refute Map.has_key?(metadata, "client")
    refute Map.has_key?(metadata, "phoenix")
    refute Map.has_key?(metadata, "absinthe")
  end

  test "hides excluded routes" do
    exclude_routes = [~r{^/secret}, ~r{^/internal}]

    assert request_url("/internal/123", exclude_routes) == "http://www.example.com/[HIDDEN]"
    assert request_url("/secret", exclude_routes) == "http://www.example.com/[HIDDEN]"
    assert request_url("/patients/secret", exclude_routes) == "http://www.example.com/patients/secret"
  end

  test "adds the Phoenix controller and action" do
    metadata =
      :get
      |> conn("/")
      |> put_private(:phoenix_controller, MyAppWeb.PageController)
      |> put_private(:phoenix_action, :index)
      |> build_metadata()

    assert metadata["phoenix"] == %{"controller" => "Elixir.MyAppWeb.PageController", "action" => "index"}
  end

  test "adds the GraphQL operations with only the included variables" do
    operation = %{operation_name: "GetPatient", variables: %{"id" => "42", "name" => "John"}}

    metadata =
      :post
      |> conn("/graphql")
      |> put_private(EhealthLogger.Absinthe.Metadata.conn_key(), [operation])
      |> build_metadata()

    assert metadata["absinthe"] == [%{"operation_name" => "GetPatient", "variables" => %{"id" => "42"}}]
  end

  test "adds the node hostname and OS process id" do
    {:ok, hostname} = :inet.gethostname()

    assert build_metadata(conn(:get, "/"))["node"] == %{
             "hostname" => to_string(hostname),
             "vm_pid" => String.to_integer(System.pid())
           }
  end

  defp request_url(path, exclude_routes) do
    build_metadata(conn(:get, path), exclude_routes)["httpRequest"]["requestUrl"]
  end

  defp build_metadata(conn, exclude_routes \\ []) do
    latency = System.convert_time_unit(1500, :millisecond, :native)

    conn
    |> MetadataFormatter.build_metadata(latency, exclude_routes, ["id"], "x-api-version")
    |> Map.new()
    |> Jason.encode!()
    |> Jason.decode!()
  end
end
