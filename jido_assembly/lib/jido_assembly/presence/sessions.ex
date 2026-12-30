defmodule Jido.Assembly.Presence.Sessions do
  @moduledoc """
  Pure bookkeeping for online browser sessions.

  Sessions are a map from session ID to `%{user_id: ..., expires_at_ms: ...}`
  plus any extra fields the caller keeps. `Jido.Assembly.Presence` owns the
  processes and signals; this module decides who is online and when a user
  joins or leaves.

  The Lynx model check in `laws/presence` verifies these rules. They use `Map`
  and `:lists` rather than `Enum`, because Lynx models those natively and
  translating `Enum` makes the check too large to run.
  """

  @doc "Stores or replaces one session."
  def put(sessions, session_id, session), do: Map.put(sessions, session_id, session)

  @doc "Splits the sessions of one user from the rest."
  def drop_user(sessions, user_id),
    do: Map.split_with(sessions, fn {_id, session} -> session.user_id == user_id end)

  @doc "Splits sessions that expired at `now_ms` from the active ones."
  def drop_expired(sessions, now_ms),
    do: Map.split_with(sessions, fn {_id, session} -> session.expires_at_ms <= now_ms end)

  @doc "Sorted IDs of users with at least one session."
  def online_user_ids(sessions),
    do: sessions |> user_ids() |> :lists.usort()

  @doc "A touch makes the user join when they were offline before it."
  def joined?(user_id, online_before), do: not :lists.member(user_id, online_before)

  @doc "A removal makes the user leave when they were online and no longer are."
  def left?(user_id, online_before, online_after),
    do: :lists.member(user_id, online_before) and not :lists.member(user_id, online_after)

  @doc "Users of the removed sessions who left, in session order."
  def left_user_ids(removed, online_before, online_after) do
    user_ids = removed |> user_ids() |> :lists.uniq()
    :lists.filter(&left?(&1, online_before, online_after), user_ids)
  end

  defp user_ids(sessions), do: :lists.map(& &1.user_id, Map.values(sessions))
end
