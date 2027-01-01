# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule AshSqlite.ExprError do
  @moduledoc false
  # SQLite only allows `RAISE()` inside of triggers, and has no other function for raising an
  # error. `json_extract/2` does raise when given an invalid path though, and includes that path
  # in the message. So we raise by using the encoded error as the path, and decode it from there.

  @prefix "ash_error: "

  @doc "The arguments of a fragment that raises `exception` with `input`"
  def fragment_arguments(exception, input) do
    input_arguments =
      input
      |> Enum.map(fn {key, value} ->
        if Ash.Expr.expr?(value) do
          [raw: "", expr: to_string(key), raw: ", ", expr: value, raw: ""]
        else
          [raw: "", expr: to_string(key), raw: ", json(", expr: Jason.encode!(value), raw: ")"]
        end
      end)
      |> Enum.intersperse(raw: ", ")
      |> Enum.concat()

    merge_raw(
      [
        raw: "json_extract('{}', '#{@prefix}' || json_object('exception', ",
        expr: inspect(exception),
        raw: ", 'input', json_object("
      ] ++ input_arguments ++ [raw: ")))"]
    )
  end

  @doc "Decodes the error from a message raised by SQLite, if it is one of ours"
  def parse(message) do
    # The wording before the quoted path depends on the SQLite version
    with [_, quoted] <- String.split(message, "'" <> @prefix, parts: 2),
         {:ok, %{"exception" => exception, "input" => input}} <-
           quoted
           |> String.replace_suffix("'", "")
           |> String.replace("''", "'")
           |> Jason.decode() do
      {:ok, Ash.Error.from_json(Module.safe_concat([exception]), input)}
    else
      _ -> :error
    end
  end

  # Fragments must alternate between `:raw` and `:expr`
  defp merge_raw([{:raw, left}, {:raw, right} | rest]),
    do: merge_raw([{:raw, left <> right} | rest])

  defp merge_raw([part | rest]), do: [part | merge_raw(rest)]
  defp merge_raw([]), do: []
end
