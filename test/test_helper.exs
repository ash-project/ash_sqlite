# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

# Turso accepts `PRAGMA case_sensitive_like` but ignores it, so LIKE stays
# case-insensitive: https://github.com/tursodatabase/turso/issues/12109
exclude =
  if Application.get_env(:ash_sqlite, :test_adapter) == Ecto.Adapters.Turso,
    do: [:case_sensitive_like],
    else: []

ExUnit.start(exclude: exclude)
ExUnit.configure(stacktrace_depth: 100)

AshSqlite.TestRepo.start_link()
AshSqlite.TransactionTestRepo.start_link()
AshSqlite.DevTestRepo.start_link()

Ecto.Adapters.SQL.Sandbox.mode(AshSqlite.TestRepo, :manual)
Ecto.Adapters.SQL.Sandbox.mode(AshSqlite.TransactionTestRepo, :manual)
Ecto.Adapters.SQL.Sandbox.mode(AshSqlite.DevTestRepo, :manual)
