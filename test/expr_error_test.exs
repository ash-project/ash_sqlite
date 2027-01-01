# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule AshSqlite.ExprErrorTest do
  use AshSqlite.RepoCase, async: false

  import Ash.Expr
  require Ash.Query

  alias AshSqlite.Test.{ExprErrorPost, Post}

  defmodule OptedOutRepo do
    @moduledoc false
    use AshSqlite.Repo, otp_app: :ash_sqlite

    def expr_error?, do: false

    def min_sqlite_version do
      %Version{major: 3, minor: 38, patch: 0}
    end
  end

  defmodule OptedOutPost do
    @moduledoc false
    use Ash.Resource,
      domain: nil,
      validate_domain_inclusion?: false,
      data_layer: AshSqlite.DataLayer

    attributes do
      uuid_primary_key(:id)
    end

    sqlite do
      table("posts")
      repo(OptedOutRepo)
      migrate?(false)
    end
  end

  defp create!(attrs), do: Ash.create!(ExprErrorPost, attrs, authorize?: false)
  defp title(post), do: Ash.get!(ExprErrorPost, post.id, authorize?: false).title

  test "the capability defaults to on, and a repo can opt out" do
    assert Ash.DataLayer.data_layer_can?(Post, :expr_error)
    refute Ash.DataLayer.data_layer_can?(OptedOutPost, :expr_error)
  end

  test "an atomic validation that passes does not raise" do
    post = create!(%{title: "draft"})

    assert Ash.update!(post, %{}, action: :publish, authorize?: false).title == "published"
    assert title(post) == "published"
  end

  test "an atomic validation is checked against the stored row, not the record" do
    stale = create!(%{title: "draft"})
    Ash.update!(stale, %{title: "it's \"archived\""}, authorize?: false)

    assert {:error, %Ash.Error.Invalid{errors: [error]}} =
             Ash.update(stale, %{}, action: :publish, authorize?: false)

    assert %Ash.Error.Changes.InvalidAttribute{field: :title, value: "it's \"archived\""} = error
    assert error.message == "it's not a \"draft\", it is %{value}"
    assert title(stale) == "it's \"archived\""
  end

  test "a bulk update that raises leaves every row untouched" do
    draft = create!(%{title: "draft"})
    archived = create!(%{title: "archived"})

    assert %Ash.BulkResult{status: :error, errors: [_ | _]} =
             Ash.bulk_update(ExprErrorPost, :publish, %{},
               strategy: :atomic,
               return_errors?: true,
               authorize?: false
             )

    assert title(draft) == "draft"
    assert title(archived) == "archived"
  end

  test "an error with no references is only raised when it is reached" do
    post = create!(%{title: "draft", score: 1})

    update = fn condition ->
      post
      |> Ash.Changeset.for_update(:update, %{})
      |> Ash.Changeset.atomic_update(
        :score,
        expr(
          if ^condition do
            error(Ash.Error.Changes.InvalidAttribute, %{field: :score, message: "no"})
          else
            score + 1
          end
        )
      )
      |> Ash.update(authorize?: false)
    end

    assert {:ok, %{score: 2}} = update.(expr(score > 5))

    assert {:error, %Ash.Error.Invalid{errors: [%{field: :score, message: "no"}]}} =
             update.(expr(score == 2))
  end

  test "an enclosing transaction is still usable after an error" do
    post = create!(%{title: "archived"})

    assert {:ok, "archived"} =
             AshSqlite.TestRepo.transaction(fn ->
               assert {:error, _} = Ash.update(post, %{}, action: :publish, authorize?: false)
               title(post)
             end)
  end

  test "actions that must be atomic but can't be return an error" do
    post = create!(%{title: "draft"})

    assert {:error, %Ash.Error.Framework{errors: [%Ash.Error.Framework.MustBeAtomic{}]}} =
             Ash.update(post, %{}, action: :not_atomic, authorize?: false)
  end

  test "policies that depend on the row return a forbidden error" do
    allowed = create!(%{title: "draft", score: 1})
    forbidden = create!(%{title: "draft", score: 2})

    assert {:ok, %{title: "new"}} = Ash.update(allowed, %{title: "new"}, authorize?: true)

    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.update(forbidden, %{title: "new"}, authorize?: true)

    assert {:error, %Ash.Error.Forbidden{}} = Ash.destroy(forbidden, authorize?: true)
    assert title(forbidden) == "draft"
    assert :ok = Ash.destroy(allowed, authorize?: true)
  end

  describe "parse/1" do
    test "supports the wording of older SQLite versions" do
      json =
        ~S({"exception":"Ash.Error.Changes.InvalidAttribute","input":{"field":"a","message":"it''s"}})

      for prefix <- ["bad JSON path: ", "JSON path error near "] do
        assert {:ok, %Ash.Error.Changes.InvalidAttribute{message: "it's"}} =
                 AshSqlite.ExprError.parse("#{prefix}'ash_error: #{json}'")
      end
    end

    test "ignores other errors" do
      assert :error = AshSqlite.ExprError.parse("bad JSON path: 'foo'")
      assert :error = AshSqlite.ExprError.parse("bad JSON path: 'ash_error: foo'")
    end
  end
end
