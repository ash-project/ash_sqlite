# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule AshSqlite.Test.ExprErrorPost do
  @moduledoc """
  Shares the `posts` table with `AshSqlite.Test.Post`, with actions and policies that raise from expressions.
  """
  use Ash.Resource,
    domain: AshSqlite.Test.Domain,
    data_layer: AshSqlite.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  defmodule MoveFromDraft do
    @moduledoc false
    use Ash.Resource.Change

    def atomic(_changeset, _opts, _context) do
      {:atomic, %{title: "published"},
       [
         {:atomic, [:title], expr(title != "draft"),
          expr(
            error(Ash.Error.Changes.InvalidAttribute, %{
              field: :title,
              value: title,
              message: "it's not a \"draft\", it is %{value}",
              vars: %{expected: "draft"}
            })
          )}
       ]}
    end
  end

  defmodule NotAtomic do
    @moduledoc false
    use Ash.Resource.Change

    def change(changeset, _opts, _context), do: changeset
    def atomic(_changeset, _opts, _context), do: {:not_atomic, "it is not atomic"}
  end

  policies do
    policy action_type([:create, :read]) do
      authorize_if(always())
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(score == 1))
    end
  end

  actions do
    default_accept(:*)
    defaults([:create, :read, :update, :destroy])

    update :publish do
      accept([])
      change(MoveFromDraft)
    end

    update :not_atomic do
      accept([])
      change(NotAtomic)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
    attribute(:score, :integer, public?: true)
    create_timestamp(:created_at)
    attribute(:updated_at, :utc_datetime_usec, default: &DateTime.utc_now/0)
  end

  sqlite do
    table("posts")
    repo(AshSqlite.TestRepo)
    # `AshSqlite.Test.Post` owns the snapshot for this table.
    migrate?(false)
  end
end
