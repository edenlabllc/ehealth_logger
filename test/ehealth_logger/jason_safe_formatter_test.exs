defmodule EhealthLogger.JasonSafeFormatterTest do
  use ExUnit.Case, async: true

  alias EhealthLogger.JasonSafeFormatter

  defmodule Plain do
    defstruct [:id, :tags]
  end

  describe "format/1" do
    test "keeps values Jason can encode" do
      for value <- [nil, true, false, :atom, 1, 1.5, "text", "héllo", [1, "two", :three], %{"a" => 1}] do
        assert JasonSafeFormatter.format(value) == value
      end
    end

    test "keeps structs that implement Jason.Encoder and Jason fragments" do
      date = ~D[2026-12-21]
      fragment = Jason.Fragment.new(~s({"a":1}))

      assert JasonSafeFormatter.format(date) == date
      assert JasonSafeFormatter.format(fragment) == fragment
    end

    test "converts structs without Jason.Encoder to maps" do
      assert JasonSafeFormatter.format(%Plain{id: 1, tags: {1, 2, 3}}) == %{id: 1, tags: [1, 2, 3]}
    end

    test "converts tuples to lists, and {key, value} pairs to maps" do
      assert JasonSafeFormatter.format({127, 0, 0, 1}) == [127, 0, 0, 1]
      assert JasonSafeFormatter.format({:status, :ok}) == %{status: :ok}
      assert JasonSafeFormatter.format({"status", {1, 2}}) == %{"status" => [1, 2]}
    end

    test "converts keyword lists to maps" do
      assert JasonSafeFormatter.format(a: 1, b: [c: "d"]) == %{a: 1, b: %{c: "d"}}
    end

    test "formats a list that only starts like a keyword list element by element" do
      assert JasonSafeFormatter.format([{:a, 1}, 2]) == [%{a: 1}, 2]
    end

    test "inspects map keys that are not strings, atoms or numbers" do
      assert JasonSafeFormatter.format(%{{1, 2} => "v", 3 => "w"}) == %{"{1, 2}" => "v", 3 => "w"}
    end

    test "inspects binaries that are not printable UTF-8" do
      assert JasonSafeFormatter.format(<<0xFF, 0x00>>) == "<<255, 0>>"
      assert JasonSafeFormatter.format(%{<<0xFF>> => 1}) == %{"<<255>>" => 1}
    end

    test "inspects pids and references" do
      pid = self()
      ref = make_ref()

      assert JasonSafeFormatter.format(pid) == inspect(pid)
      assert JasonSafeFormatter.format(ref) == inspect(ref)
    end

    test "turns metadata Jason can not encode into metadata it can" do
      metadata = %{
        conn: %Plain{id: self(), tags: [{:ref, make_ref()}]},
        peer: {{127, 0, 0, 1}, 4000},
        raw: <<0xFF>>,
        opts: [timeout: 5_000, on_error: &IO.inspect/1]
      }

      assert {:error, _} = Jason.encode(metadata)
      assert {:ok, _json} = metadata |> JasonSafeFormatter.format() |> Jason.encode()
    end
  end
end
