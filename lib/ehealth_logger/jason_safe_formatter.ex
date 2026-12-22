defmodule EhealthLogger.JasonSafeFormatter do
  @moduledoc """
  Converts Logger metadata into data that `Jason` can always encode, so that unexpected metadata never crashes logging.
  """

  @doc """
  Makes `data` safe to pass to `Jason.encode!/1`:

    * atoms, numbers and structs that implement `Jason.Encoder` (including `Jason.Fragment`) are kept as they are;
    * structs that don't implement `Jason.Encoder` become maps;
    * maps and lists are formatted element by element;
    * keyword lists and `{key, value}` tuples become maps, other tuples become lists;
    * binaries that are not printable UTF-8, and anything else, are inspected.
  """
  @spec format(term()) :: term()
  def format(data) when is_atom(data) or is_number(data), do: data

  def format(%_{} = data) do
    # Jason.Encoder falls back to Any for the structs that don't implement it
    if Jason.Encoder.impl_for(data) == Jason.Encoder.Any do
      data |> Map.from_struct() |> format()
    else
      data
    end
  end

  def format(%{} = data) do
    for {key, value} <- data, into: %{}, do: {format_map_key(key), format(value)}
  end

  def format([{key, _} | _] = data) when is_atom(key) do
    Map.new(data, fn {key, value} -> {format_map_key(key), format(value)} end)
  rescue
    _ -> for(d <- data, do: format(d))
  end

  def format({key, data}) when is_binary(key) or is_atom(key), do: %{format_map_key(key) => format(data)}
  def format(data) when is_tuple(data), do: data |> Tuple.to_list() |> format()
  def format(data) when is_binary(data), do: format_binary(data)
  def format(data) when is_list(data), do: for(d <- data, do: format(d))
  def format(data), do: inspect(data, pretty: true, width: 80)

  defp format_map_key(key) when is_binary(key), do: format_binary(key)
  defp format_map_key(key) when is_atom(key) or is_number(key), do: key
  defp format_map_key(key), do: inspect(key)

  defp format_binary(data) do
    if String.valid?(data) and String.printable?(data), do: data, else: inspect(data)
  end
end
