defmodule EhealthLogger.Absinthe.MetadataTest do
  use ExUnit.Case, async: true

  import Plug.Test, only: [conn: 2]

  alias Absinthe.Blueprint
  alias Absinthe.Blueprint.{Document, Input}
  alias EhealthLogger.Absinthe.Metadata

  test "put/2 collects the name and variables of the current operation" do
    variables = [
      {"id", %Input.String{value: "42"}},
      {"page", %Input.Integer{value: 2}},
      {"filter", %Input.Object{fields: [%Input.Field{name: "active", input_value: raw(%Input.Boolean{value: true})}]}},
      {"tags", %Input.List{items: [raw(%Input.Enum{value: "NEW", source_location: nil}), raw(%Input.Null{})]}},
      {"cursor", nil}
    ]

    conn = :post |> conn("/graphql") |> Metadata.put(blueprint("GetPatient", variables))

    assert Metadata.get(conn) == [
             %{
               operation_name: "GetPatient",
               variables: %{
                 "id" => "42",
                 "page" => 2,
                 "filter" => %{"active" => true},
                 "tags" => ["NEW", nil],
                 "cursor" => nil
               }
             }
           ]
  end

  test "put/2 keeps the metadata of earlier operations, newest first" do
    conn = :post |> conn("/graphql") |> Metadata.put(blueprint("First", [])) |> Metadata.put(blueprint("Second", []))

    assert [%{operation_name: "Second"}, %{operation_name: "First"}] = Metadata.get(conn)
  end

  test "put/2 ignores blueprints without operations" do
    conn = conn(:post, "/graphql")

    assert Metadata.put(conn, %Blueprint{}) == conn
    assert Metadata.get(conn) == nil
  end

  test "filter_variables/2 keeps only the included variables" do
    metadata = %{operation_name: "GetPatient", variables: %{"id" => "42", "name" => "John"}}

    assert Metadata.filter_variables(metadata, ["id"]) == %{metadata | variables: %{"id" => "42"}}
    assert Metadata.filter_variables([metadata, metadata], []) == List.duplicate(%{metadata | variables: %{}}, 2)
  end

  defp blueprint(operation_name, variables) do
    definitions =
      for {name, value} <- variables, do: %Document.VariableDefinition{name: name, type: nil, provided_value: value}

    %Blueprint{
      operations: [
        %Document.Operation{name: "Other", type: :query},
        %Document.Operation{name: operation_name, type: :query, current: true, variable_definitions: definitions}
      ]
    }
  end

  defp raw(content), do: %Input.Value{raw: %Input.RawValue{content: content}, normalized: nil}
end
