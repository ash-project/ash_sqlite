# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule AshSqlite.DataLayer.Info do
  @moduledoc "Introspection functions for "

  alias Spark.Dsl.Extension

  @doc "The configured repo for a resource"
  def repo(resource, type \\ :mutate) do
    case Extension.get_opt(resource, [:sqlite], :repo, nil, true) do
      fun when is_function(fun, 2) ->
        if inline_fn?(fun, resource) do
          raise_inline_repo_fn!(resource)
        else
          fun.(resource, type)
        end

      repo ->
        repo
    end
  end

  @doc """
  Whether Ash may wrap write actions on this resource in a transaction.

  Declared on the repo, via `c:AshSqlite.Repo.write_transactions?/0`, because
  everything that makes a transaction safe on SQLite — the pool size, the busy
  timeout, whether the connection is read only — is repo configuration.
  """
  def write_transactions?(resource) do
    repo(resource, :mutate).write_transactions?()
  end

  @doc """
  Whether expressions on this resource may raise errors.

  Declared on the repo, via `c:AshSqlite.Repo.expr_error?/0`.
  """
  def expr_error?(resource) do
    repo(resource, :mutate).expr_error?()
  end

  defp inline_fn?(fun, resource) do
    {:module, module} = Function.info(fun, :module)

    module == resource_module(resource) and not :erlang.module_loaded(module)
  end

  defp raise_inline_repo_fn!(resource) do
    raise Spark.Error.DslError,
      module: resource_module(resource),
      path: [:sqlite, :repo],
      message: """
      `repo` was given an inline `fn`, which cannot be resolved.

      Spark compiles an inline `fn` into a function on the resource itself, and the
      repo is asked for while that module is still compiling, so there is nothing to
      call. Capture a named function in another module instead:

          defmodule MyApp.Routing do
            def repo(_resource, :mutate), do: MyApp.Repo
            def repo(_resource, :read), do: MyApp.Repo.ReadOnly
          end

          sqlite do
            repo &MyApp.Routing.repo/2
          end
      """
  end

  defp resource_module(resource) when is_atom(resource), do: resource

  defp resource_module(dsl_state),
    do: Spark.Dsl.Transformer.get_persisted(dsl_state, :module)

  @doc "Checks a version requirement against the resource's repo's sqlite version"
  def sqlite_version_matches?(resource, requirement) do
    resource
    |> min_sqlite_version()
    |> Version.match?(requirement)
  end

  @doc "Gets the resource's repo's sqlite version"
  def min_sqlite_version(resource) do
    case repo(resource, :read).min_sqlite_version() do
      %Version{} = version ->
        version

      string when is_binary(string) ->
        IO.warn(
          "Got a `string` for min_sqlite_version, expected a `Version` struct. Got: #{inspect(string)}. Please call `Version.parse!` before returning the value."
        )

        Version.parse!(string)
    end
  end

  @doc "The configured table for a resource"
  def table(resource) do
    Extension.get_opt(resource, [:sqlite], :table, nil, true)
  end

  @doc "The configured references for a resource"
  def references(resource) do
    Extension.get_entities(resource, [:sqlite, :references])
  end

  @doc "The configured reference for a given relationship of a  resource"
  def reference(resource, relationship) do
    resource
    |> Extension.get_entities([:sqlite, :references])
    |> Enum.find(&(&1.relationship == relationship))
  end

  @doc "A keyword list of customized migration types"
  def migration_types(resource) do
    Extension.get_opt(resource, [:sqlite], :migration_types, [])
  end

  @doc "A keyword list of customized migration defaults"
  def migration_defaults(resource) do
    Extension.get_opt(resource, [:sqlite], :migration_defaults, [])
  end

  @doc "A list of attributes to be ignored when generating migrations"
  def migration_ignore_attributes(resource) do
    Extension.get_opt(resource, [:sqlite], :migration_ignore_attributes, [])
  end

  @doc "The configured custom_indexes for a resource"
  def custom_indexes(resource) do
    Extension.get_entities(resource, [:sqlite, :custom_indexes])
  end

  @doc "The configured custom_statements for a resource"
  def custom_statements(resource) do
    Extension.get_entities(resource, [:sqlite, :custom_statements])
  end

  @doc "The configured polymorphic_reference_on_delete for a resource"
  def polymorphic_on_delete(resource) do
    Extension.get_opt(resource, [:sqlite, :references], :polymorphic_on_delete, nil, true)
  end

  @doc "The configured polymorphic_reference_on_update for a resource"
  def polymorphic_on_update(resource) do
    Extension.get_opt(resource, [:sqlite, :references], :polymorphic_on_update, nil, true)
  end

  @doc "The configured polymorphic_reference_name for a resource"
  def polymorphic_name(resource) do
    Extension.get_opt(resource, [:sqlite, :references], :polymorphic_name, nil, true)
  end

  @doc "The configured polymorphic? for a resource"
  def polymorphic?(resource) do
    Extension.get_opt(resource, [:sqlite], :polymorphic?, nil, true)
  end

  @doc "The configured unique_index_names"
  def unique_index_names(resource) do
    Extension.get_opt(resource, [:sqlite], :unique_index_names, [], true)
  end

  @doc "The configured exclusion_constraint_names"
  def exclusion_constraint_names(resource) do
    Extension.get_opt(resource, [:sqlite], :exclusion_constraint_names, [], true)
  end

  @doc "The configured identity_index_names"
  def identity_index_names(resource) do
    Extension.get_opt(resource, [:sqlite], :identity_index_names, [], true)
  end

  @doc "Identities not to include in the migrations"
  def skip_identities(resource) do
    Extension.get_opt(resource, [:sqlite], :skip_identities, [], true)
  end

  @doc "The configured foreign_key_names"
  def foreign_key_names(resource) do
    Extension.get_opt(resource, [:sqlite], :foreign_key_names, [], true)
  end

  @doc "Whether or not the resource should be included when generating migrations"
  def migrate?(resource) do
    Extension.get_opt(resource, [:sqlite], :migrate?, nil, true)
  end

  @doc "A list of keys to always include in upserts."
  def global_upsert_keys(resource) do
    Extension.get_opt(resource, [:sqlite], :global_upsert_keys, [])
  end

  @doc "A stringified version of the base_filter, to be used in a where clause when generating unique indexes"
  def base_filter_sql(resource) do
    Extension.get_opt(resource, [:sqlite], :base_filter_sql, nil)
  end

  @doc "Skip generating unique indexes when generating migrations"
  def skip_unique_indexes(resource) do
    Extension.get_opt(resource, [:sqlite], :skip_unique_indexes, [])
  end

  @doc "Whether the migration generator should create a strict table"
  def strict?(resource) do
    Extension.get_opt(resource, [:sqlite], :strict?, false)
  end
end
