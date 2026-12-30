# Model check of the online-session rules behind Jido.Assembly.Presence.
#
# PresenceModel follows Presence's callbacks through the real
# Jido.Assembly.Presence.Sessions functions, without the Phoenix Presence
# processes and Jido signals, which Lynx cannot translate. Each joined/left
# event stands for the signal pair Presence emits. Like Sessions, these modules
# avoid Enum so the check stays small.

defmodule Jido.Assembly.PresenceLaws.PresenceModel do
  use Lynx.Recorder
  use GenServer

  alias Jido.Assembly.Presence.Sessions

  def init(_arg), do: {:ok, %{}}

  # Presence.handle_call({:touch, ...})
  def handle_call({:touch, session_id, user_id, expires_at_ms}, _from, sessions) do
    before = Sessions.online_user_ids(sessions)
    session = %{user_id: user_id, expires_at_ms: expires_at_ms}
    next = Sessions.put(sessions, session_id, session)
    events = if Sessions.joined?(user_id, before), do: [{:joined, user_id}], else: []
    {:reply, events, next}
  end

  # Presence.handle_call({:mark_left, ...})
  def handle_call({:leave, user_id}, _from, sessions) do
    before = Sessions.online_user_ids(sessions)
    {_removed, next} = Sessions.drop_user(sessions, user_id)
    after_ids = Sessions.online_user_ids(next)
    events = if Sessions.left?(user_id, before, after_ids), do: [{:left, user_id}], else: []
    {:reply, events, next}
  end

  # Presence.handle_info(:prune), triggered by clients to explore every timing.
  def handle_call({:prune, now_ms}, _from, sessions) do
    before = Sessions.online_user_ids(sessions)
    {expired, next} = Sessions.drop_expired(sessions, now_ms)
    left = Sessions.left_user_ids(expired, before, Sessions.online_user_ids(next))
    {:reply, :lists.map(&{:left, &1}, left), next}
  end

  # The defaults from `use GenServer` call inspect/1, which Lynx cannot translate.
  def handle_cast(_request, sessions), do: {:noreply, sessions}
  def handle_info(_message, sessions), do: {:noreply, sessions}
end

defmodule Jido.Assembly.PresenceLaws.Tab do
  # One browser tab. Each turn it heartbeats, stops heartbeating (its session
  # expires at the next prune), leaves, or triggers the periodic prune.
  use Lynx.Recorder
  use Lynx.Client

  def init(%{presence: presence}, {user_id, session_id}),
    do: %{presence: presence, user_id: user_id, session_id: session_id}

  def turn(tab) do
    choices do
      :heartbeat -> touch(tab, 2)
      :go_idle -> touch(tab, 1)
      :leave -> GenServer.call(tab.presence, {:leave, tab.user_id}, :infinity)
      :prune -> GenServer.call(tab.presence, {:prune, 1}, :infinity)
    end

    {:ok, tab}
  end

  defp touch(tab, expires_at_ms),
    do:
      GenServer.call(
        tab.presence,
        {:touch, tab.session_id, tab.user_id, expires_at_ms},
        :infinity
      )
end

defmodule Jido.Assembly.PresenceLaws.Signals do
  # Joined minus left events per user, as signal observers see them.
  use Lynx.Recorder
  use Lynx.Collector

  def init(_arg), do: %{}

  def collect({:call, _request, events, _from}, balance) when is_list(events),
    do: :lists.foldl(&count/2, balance, events)

  def collect(_event, balance), do: balance

  defp count({:joined, user_id}, balance), do: Map.update(balance, user_id, 1, &(&1 + 1))
  defp count({:left, user_id}, balance), do: Map.update(balance, user_id, -1, &(&1 - 1))
end

defmodule Jido.Assembly.PresenceLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Jido.Assembly.Presence.Sessions
  alias Jido.Assembly.PresenceLaws.{PresenceModel, Signals, Tab}

  @moduletag timeout: :infinity

  laws "presence sessions" do
    def balanced?(sessions, balance) do
      online = Sessions.online_user_ids(sessions)

      :lists.all(
        fn user_id ->
          expected = if :lists.member(user_id, online), do: 1, else: 0
          Map.get(balance, user_id, 0) == expected
        end,
        ["user:maggie", "user:nolan"]
      )
    end

    # Maggie has two tabs. However they heartbeat, go idle, leave, and prune,
    # over any number of turns, signal observers agree with the session table:
    # an online user has joined exactly once more than they left, and an
    # offline user is balanced. So a second tab never announces a duplicate
    # join, and losing one of two tabs never announces a leave.
    server_law two_tabs_signal_one_presence,
      servers: [presence: {PresenceModel, nil}],
      clients: [
        desktop: {Tab, {"user:maggie", "session:desktop"}},
        laptop: {Tab, {"user:maggie", "session:laptop"}}
      ],
      bound: [turns: :infinity, instances: 1],
      history: {Signals, nil},
      invariants: [presence: balanced?(state, history)],
      trust: :native,
      proof: ~LEAN"""
      first | lynx_check | lynx_counterexample
      """

    # Maggie and Nolan each have a tab. The same agreement holds, so one
    # user's leave or expiry never changes what observers see for the other.
    server_law users_signal_independently,
      servers: [presence: {PresenceModel, nil}],
      clients: [
        maggie: {Tab, {"user:maggie", "session:maggie"}},
        nolan: {Tab, {"user:nolan", "session:nolan"}}
      ],
      bound: [turns: :infinity, instances: 1],
      history: {Signals, nil},
      invariants: [presence: balanced?(state, history)],
      trust: :native,
      proof: ~LEAN"""
      first | lynx_check | lynx_counterexample
      """
  end
end
