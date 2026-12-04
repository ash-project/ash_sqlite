# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

# Integration tests for ex_turso's `Ecto.Adapters.Turso` adapter. They only run
# when the optional `:ex_turso` dependency is available (it builds a Rust NIF).

if Code.ensure_loaded?(Ecto.Adapters.Turso) do
  defmodule AshSqlite.TursoTestRepo do
    @moduledoc false
    use AshSqlite.Repo,
      otp_app: :ash_sqlite,
      adapter: Ecto.Adapters.Turso

    def min_sqlite_version do
      %Version{major: 3, minor: 38, patch: 0}
    end
  end

  defmodule AshSqlite.TursoTest.Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule AshSqlite.TursoTest.Account do
    @moduledoc false
    use Ash.Resource,
      domain: AshSqlite.TursoTest.Domain,
      data_layer: AshSqlite.DataLayer

    sqlite do
      table "turso_accounts"
      repo AshSqlite.TursoTestRepo
    end

    actions do
      defaults([:read, create: [:email]])
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:email, :string, allow_nil?: false, public?: true)
    end

    identities do
      identity(:unique_email, [:email])
    end
  end

  defmodule AshSqlite.TursoAdapterSupportTest do
    use ExUnit.Case, async: false

    require Ash.Query

    alias AshSqlite.TursoTest.Account
    alias AshSqlite.TursoTestRepo

    setup_all do
      dir = Path.join(System.tmp_dir!(), "ash_sqlite_turso_#{System.unique_integer([:positive])}")
      File.mkdir_p!(dir)

      start_supervised!({TursoTestRepo, database: Path.join(dir, "test.db"), pool_size: 1})

      TursoTestRepo.query!("""
      CREATE TABLE turso_accounts (id TEXT PRIMARY KEY, email TEXT NOT NULL)
      """)

      TursoTestRepo.query!(
        "CREATE UNIQUE INDEX turso_accounts_unique_email_index ON turso_accounts (email)"
      )

      on_exit(fn -> File.rm_rf!(dir) end)
      :ok
    end

    test "repo verification accepts Ecto.Adapters.Turso" do
      assert TursoTestRepo.__adapter__() == Ecto.Adapters.Turso
      assert AshSqlite.DataLayer.Info.repo(Account) == TursoTestRepo
    end

    test "creates and reads records" do
      assert {:ok, %{email: "a@example.com"}} =
               Account
               |> Ash.Changeset.for_create(:create, %{email: "a@example.com"})
               |> Ash.create()

      assert [%{email: "a@example.com"}] =
               Account
               |> Ash.Query.filter(email == "a@example.com")
               |> Ash.read!()
    end

    test "maps UNIQUE constraint violations to InvalidAttribute errors" do
      Account
      |> Ash.Changeset.for_create(:create, %{email: "dup@example.com"})
      |> Ash.create!()

      assert {:error, %Ash.Error.Invalid{errors: errors}} =
               Account
               |> Ash.Changeset.for_create(:create, %{email: "dup@example.com"})
               |> Ash.create()

      assert [%Ash.Error.Changes.InvalidAttribute{field: :email}] = errors
    end
  end
end
