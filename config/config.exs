# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

import Config

if Mix.env() == :dev do
  config :git_ops,
    mix_project: AshSqlite.MixProject,
    changelog_file: "CHANGELOG.md",
    repository_url: "https://github.com/ash-project/ash_sqlite",
    # Instructs the tool to manage your mix version in your `mix.exs` file
    # See below for more information
    manage_mix_version?: true,
    # Instructs the tool to manage the version in your README.md
    # Pass in `true` to use `"README.md"` or a string to customize
    manage_readme_version: [
      "README.md",
      "documentation/tutorials/getting-started-with-ash-sqlite.md"
    ],
    version_tag_prefix: "v"
end

if Mix.env() == :test do
  config :ash, :validate_domain_resource_inclusion?, false
  config :ash, :validate_domain_config_inclusion?, false
  config :ash, :default_string_length_count, :codepoints
  config :ash, :warn_on_transaction_hooks?, false

  # The adapter every test repo is compiled with. CI runs the whole suite on
  # Turso by setting ASH_SQLITE_ADAPTER=turso (see .github/workflows/elixir.yml).
  config :ash_sqlite,
         :test_adapter,
         if(System.get_env("ASH_SQLITE_ADAPTER") == "turso",
           do: Ecto.Adapters.Turso,
           else: Ecto.Adapters.SQLite3
         )

  config :ash_sqlite, AshSqlite.TestRepo,
    database: Path.join(__DIR__, "../test/test.db"),
    pool_size: 1,
    migration_lock: false,
    pool: Ecto.Adapters.SQL.Sandbox,
    migration_primary_key: [name: :id, type: :binary_id]

  config :ash_sqlite, AshSqlite.TransactionTestRepo,
    database: Path.join(__DIR__, "../test/test.db"),
    pool_size: 1,
    migration_lock: false,
    pool: Ecto.Adapters.SQL.Sandbox,
    migration_primary_key: [name: :id, type: :binary_id]

  config :ash_sqlite, AshSqlite.DevTestRepo,
    database: Path.join(__DIR__, "../test/dev_test.db"),
    pool_size: 1,
    migration_lock: false,
    pool: Ecto.Adapters.SQL.Sandbox,
    migration_primary_key: [name: :id, type: :binary_id]

  # A template repo, started once per tenant as an anonymous instance.
  config :ash_sqlite, AshSqlite.TenantTestRepo,
    pool_size: 1,
    migration_lock: false,
    migration_primary_key: [name: :id, type: :binary_id]

  config :ash_sqlite,
    ecto_repos: [AshSqlite.TestRepo, AshSqlite.DevTestRepo],
    ash_domains: [
      AshSqlite.Test.Domain
    ]

  config :logger, level: :warning
end
