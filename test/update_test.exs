# SPDX-FileCopyrightText: 2023 ash_sqlite contributors <https://github.com/ash-project/ash_sqlite/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule AshSqlite.Test.UpdateTest do
  use AshSqlite.RepoCase, async: false
  alias AshSqlite.Test.Post

  import Ash.Expr
  require Ash.Query

  test "updating a map attribute with update_timestamp works" do
    post =
      Post
      |> Ash.Changeset.for_create(:create, %{
        title: "test",
        stuff: %{}
      })
      |> Ash.create!()

    assert post.stuff == %{}

    updated =
      post
      |> Ash.Changeset.for_update(:update, %{
        stuff: %{"upload_status" => "testing"}
      })
      |> Ash.update!()

    assert updated.stuff == %{"upload_status" => "testing"}
  end

  test "updating a map attribute with a specific update action works" do
    post =
      Post
      |> Ash.Changeset.for_create(:create, %{
        title: "test",
        stuff: %{}
      })
      |> Ash.create!()

    assert post.stuff == %{}

    updated =
      post
      |> Ash.Changeset.for_update(:update_stuff, %{
        stuff: %{"upload_status" => "testing"}
      })
      |> Ash.update!()

    assert updated.stuff == %{"upload_status" => "testing"}
  end

  test "updating a map attribute on resource without authorizer triggers atomic update and works" do
    alias AshSqlite.Test.Device

    device =
      Device
      |> Ash.Changeset.for_create(:create, %{
        id: "1",
        name: "test",
        entity: %{}
      })
      |> Ash.create!()

    assert device.entity == %{}

    updated =
      device
      |> Ash.Changeset.for_update(:update_entity, %{
        entity: %{"upload_status" => "testing"}
      })
      |> Ash.update!()

    assert updated.entity == %{"upload_status" => "testing"}
  end

  test "updating a record when multiple records are in the table will only update the desired record" do
    # This test is here because of a previous bug in update that caused
    # all records in the table to be updated.
    id_1 = Ash.UUID.generate()
    id_2 = Ash.UUID.generate()

    new_post_1 =
      Post
      |> Ash.Changeset.for_create(:create, %{
        id: id_1,
        title: "new_post_1"
      })
      |> Ash.create!()

    _new_post_2 =
      Post
      |> Ash.Changeset.for_create(:create, %{
        id: id_2,
        title: "new_post_2"
      })
      |> Ash.create!()

    {:ok, updated_post_1} =
      new_post_1
      |> Ash.Changeset.for_update(:update, %{
        title: "new_post_1_updated"
      })
      |> Ash.update()

    # It is deliberate that post 2 is re-fetched from the db after the
    # update to post 1. This ensure that post 2 was not updated.
    post_2 = Ash.get!(Post, id_2)

    assert updated_post_1.id == id_1
    assert updated_post_1.title == "new_post_1_updated"

    assert post_2.id == id_2
    assert post_2.title == "new_post_2"
  end

  test "an update with nothing to set still respects the changeset's filter" do
    post = Ash.create!(Post, %{title: "stale"})
    Ash.update!(post, %{title: "changed"})

    update = fn title ->
      post
      |> Ash.Changeset.for_update(:update, %{})
      |> Ash.Changeset.filter(expr(title == ^title))
      |> then(&AshSqlite.DataLayer.update(Post, &1))
    end

    assert {:error, %Ash.Error.Changes.StaleRecord{}} = update.("stale")
    assert {:ok, %{id: id}} = update.("changed")
    assert id == post.id
  end
end
