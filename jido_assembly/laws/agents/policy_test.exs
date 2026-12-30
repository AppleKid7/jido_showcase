defmodule Jido.Assembly.Agents.PolicyLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Jido.Assembly.Agents.Policy

  laws "agent round policy" do
    def within?(value, low, high), do: is_integer(value) and value >= low and value <= high

    def admitted_within_limit?(prompt_message_id, completed_rounds, requested_limit) do
      limit = Policy.round_limit(requested_limit)

      case Policy.admit_round(prompt_message_id, completed_rounds, limit) do
        {:ok, round_index} -> round_index == completed_rounds + 1 and round_index <= limit
        {:error, {:round_limit_reached, ^limit}} -> completed_rounds >= limit
        _other -> false
      end
    end

    # Whatever a caller passes as `:max_agents`, a round runs one to three agents.
    law agent_count_bounded(requested),
      ensures: within?(Policy.agent_count(requested), 1, 3),
      proof: ~LEAN"""
      cases requested <;>
        simp [«agent_count_bounded:ensures/1», «within?/3»,
          Elixir.Jido.Assembly.Agents.Policy.«agent_count/1»,
          Elixir.Jido.Assembly.Agents.Policy.«clamp/3»] <;> omega
      """

    # Whatever a caller passes as `:round_limit`, a prompt allows one or two rounds.
    law round_limit_bounded(requested),
      ensures: within?(Policy.round_limit(requested), 1, 2),
      proof: ~LEAN"""
      cases requested <;>
        simp [«round_limit_bounded:ensures/1», «within?/3»,
          Elixir.Jido.Assembly.Agents.Policy.«round_limit/1»,
          Elixir.Jido.Assembly.Agents.Policy.«clamp/3»] <;> omega
      """

    # A round is admitted only below the limit, and it is the next round.
    # Rejected rounds report the effective limit.
    law admitted_round_within_limit(prompt_message_id, completed_rounds, requested_limit),
      requires:
        prompt_message_id != nil and is_integer(completed_rounds) and completed_rounds >= 0,
      ensures: admitted_within_limit?(prompt_message_id, completed_rounds, requested_limit),
      proof: ~LEAN"""
      obtain ⟨n, rfl⟩ : ∃ n, completed_rounds = .integer n := by
        cases completed_rounds <;>
          simp [«admitted_round_within_limit:requires/3»] at requires ⊢
      by_cases nil : prompt_message_id = .atom "nil"
      · subst nil
        simp [«admitted_round_within_limit:requires/3»] at requires
        exact absurd (Erlang.erlang.«==/2_self» _) ((Erlang.erlang.«/=/2_iff» _ _).1 requires.1)
      · cases requested_limit <;>
          simp [«admitted_round_within_limit:ensures/3», «admitted_within_limit?/3»,
            Elixir.Jido.Assembly.Agents.Policy.«round_limit/1»,
            Elixir.Jido.Assembly.Agents.Policy.«clamp/3»,
            Elixir.Jido.Assembly.Agents.Policy.«admit_round/3»] <;>
          split <;> simp_all <;> omega
      """

    # Without a prompt, no round is admitted.
    law missing_prompt_never_admitted(completed_rounds, requested_limit),
      ensures:
        Policy.admit_round(nil, completed_rounds, Policy.round_limit(requested_limit)) ==
          {:error, :missing_prompt},
      proof: ~LEAN"""
      cases requested_limit <;>
        simp [«missing_prompt_never_admitted:ensures/2»,
          Elixir.Jido.Assembly.Agents.Policy.«round_limit/1»,
          Elixir.Jido.Assembly.Agents.Policy.«clamp/3»,
          Elixir.Jido.Assembly.Agents.Policy.«admit_round/3»]
      """
  end
end
