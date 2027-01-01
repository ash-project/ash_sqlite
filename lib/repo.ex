# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule AshSqlite.Repo do
  @moduledoc """
  Resources that use `AshSqlite.DataLayer` use a `Repo` to access the database.

  This repo is a thin wrapper around an `Ecto.Repo`.

  You can use `Ecto.Repo`'s `init/2` to configure your repo like normal, but
  instead of returning `{:ok, config}`, use `super(config)` to pass the
  configuration to the `AshSqlite.Repo` implementation.

  ## Additional Repo Configuration

  Because an `AshPostgres.Repo` is also an `Ecto.Repo`, it has all of the same callbacks.

  In the `c:Ecto.Repo.init/2` callback, you can configure the following additional items:

  - `:tenant_migrations_path` - The path where your tenant migrations are stored (only relevant for a multitenant implementation)
  - `:snapshots_path` - The path where the resource snapshots for the migration generator are stored.

  In the repo's application config, as it is read before `init/2` runs:

  - `:tenants` - Opens one database file per tenant. See `AshSqlite.MultiTenancy` for its options.
  """

  @doc "Use this to inform the data layer about what extensions are installed"
  @callback installed_extensions() :: [String.t()]

  @doc """
  Use this to inform the data layer about the oldest potential sqlite version it will be run on.
  """
  @callback min_sqlite_version() :: Version.t()

  @doc "Whether Ash may wrap write actions on this repo's resources in a transaction"
  @callback write_transactions?() :: boolean()

  @doc """
  Whether expressions on this repo's resources may raise errors, via `error/2`. Defaults to `true`.

  This lets Ash check validations, and things like `AshStateMachine`'s `transition_state`,
  against the stored row as part of the `UPDATE`, instead of against the record in memory.

  It was added, on by default, in 0.4. Compared to earlier versions:

  - Update actions with `require_atomic? true` (the default) that can't be done atomically
    return `Ash.Error.Framework.MustBeAtomic`, instead of silently running non-atomically.
    Set `require_atomic? false` on those actions.
  - Bulk updates and destroys no longer default to the `:stream` strategy.
  - Unauthorized updates and destroys return a forbidden error by default, where they would
    otherwise have been filtered out.

  Override it to return `false` to keep the earlier behavior.
  """
  @callback expr_error?() :: boolean()

  @doc """
  The repo instance, a pid or a registered name, that `tenant`'s statements run on.

  Implementing this makes the repo a tenant repo, for `strategy :context`: each
  tenant has its own database file, and the tenant is applied by choosing the
  instance. Every resource on a tenant repo must use `strategy :context`, so put
  tables shared across tenants on a repo module of their own.

  `AshSqlite.MultiTenancy.tenant_repo/3` is a default implementation that opens
  one database file per tenant.

  `context.type` is `:read` for queries and aggregates, and `:mutate` for writes and
  for opening a transaction.
  """
  @callback tenant_repo(
              tenant :: term(),
              context :: %{resource: Ash.Resource.t(), type: :read | :mutate}
            ) :: pid() | atom()

  @optional_callbacks tenant_repo: 2

  @doc "The path where your migrations are stored"
  @callback migrations_path() :: String.t() | nil
  @doc "Allows overriding a given migration type for *all* fields, for example if you wanted to always use :timestamptz for :utc_datetime fields"
  @callback override_migration_type(atom) :: atom

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      otp_app = opts[:otp_app] || raise("Must configure OTP app")
      adapter = opts[:adapter] || Ecto.Adapters.SQLite3

      use Ecto.Repo,
        adapter: adapter,
        otp_app: otp_app

      defoverridable child_spec: 1

      @behaviour AshSqlite.Repo
      @ash_sqlite_otp_app otp_app
      @before_compile AshSqlite.Repo.BeforeCompile

      defoverridable insert: 2, insert: 1, insert!: 2, insert!: 1

      def child_spec(opts) do
        AshSqlite.MultiTenancy.Supervisor.child_spec(
          __MODULE__,
          Keyword.merge(Application.get_env(@ash_sqlite_otp_app, __MODULE__, []), opts),
          super(Keyword.delete(opts, :tenants))
        )
      end

      def installed_extensions, do: []
      def migrations_path, do: nil
      def write_transactions?, do: false
      def expr_error?, do: true
      def override_migration_type(type), do: type

      def init(_, config) do
        new_config =
          config
          |> Keyword.drop([:tenant, :tenants])
          |> Keyword.put(:installed_extensions, installed_extensions())
          |> Keyword.put(:migrations_path, migrations_path())
          |> Keyword.put(:case_sensitive_like, :on)

        {:ok, new_config}
      end

      def insert(struct_or_changeset, opts \\ []) do
        struct_or_changeset
        |> to_ecto()
        |> then(fn value ->
          repo = get_dynamic_repo()

          Ecto.Repo.Schema.insert(
            __MODULE__,
            repo,
            value,
            Ecto.Repo.Supervisor.tuplet(repo, prepare_opts(:insert, opts))
          )
        end)
        |> from_ecto()
      end

      def insert!(struct_or_changeset, opts \\ []) do
        struct_or_changeset
        |> to_ecto()
        |> then(fn value ->
          repo = get_dynamic_repo()

          Ecto.Repo.Schema.insert!(
            __MODULE__,
            repo,
            value,
            Ecto.Repo.Supervisor.tuplet(repo, prepare_opts(:insert, opts))
          )
        end)
        |> from_ecto()
      end

      def from_ecto({:ok, result}), do: {:ok, from_ecto(result)}
      def from_ecto({:error, _} = other), do: other

      def from_ecto(nil), do: nil

      def from_ecto(value) when is_list(value) do
        Enum.map(value, &from_ecto/1)
      end

      def from_ecto(%resource{} = record) do
        if Spark.Dsl.is?(resource, Ash.Resource) do
          empty = struct(resource)

          resource
          |> Ash.Resource.Info.relationships()
          |> Enum.reduce(record, fn relationship, record ->
            case Map.get(record, relationship.name) do
              %Ecto.Association.NotLoaded{} ->
                Map.put(record, relationship.name, Map.get(empty, relationship.name))

              value ->
                Map.put(record, relationship.name, from_ecto(value))
            end
          end)
        else
          record
        end
      end

      def from_ecto(other), do: other

      def to_ecto(nil), do: nil

      def to_ecto(value) when is_list(value) do
        Enum.map(value, &to_ecto/1)
      end

      def to_ecto(%Ecto.Changeset{} = changeset) do
        Map.put(changeset, :data, to_ecto(changeset.data))
      end

      def to_ecto(%resource{} = record) do
        if Spark.Dsl.is?(resource, Ash.Resource) do
          resource
          |> Ash.Resource.Info.relationships()
          |> Enum.reduce(record, fn relationship, record ->
            value =
              case Map.get(record, relationship.name) do
                %Ash.NotLoaded{} ->
                  %Ecto.Association.NotLoaded{
                    __field__: relationship.name,
                    __cardinality__: relationship.cardinality
                  }

                value ->
                  to_ecto(value)
              end

            Map.put(record, relationship.name, value)
          end)
        else
          record
        end
      end

      def to_ecto(other), do: other

      defoverridable init: 2,
                     installed_extensions: 0,
                     override_migration_type: 1,
                     write_transactions?: 0,
                     expr_error?: 0
    end
  end
end
