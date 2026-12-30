defmodule Jido.Assembly.Agents.Policy do
  @moduledoc """
  Safety limits for agent rounds.

  These rules are pure so they can be verified independently of the Runtime,
  storage, and model calls that `Jido.Assembly.Agents` coordinates.
  """

  @max_agents_per_round 3
  @max_rounds_per_prompt 2

  def max_agents_per_round, do: @max_agents_per_round
  def max_rounds_per_prompt, do: @max_rounds_per_prompt

  @doc "Number of agents a round may run, for any requested value."
  def agent_count(requested), do: clamp(requested, 1, @max_agents_per_round)

  @doc "Rounds allowed per human prompt, for any requested value."
  def round_limit(requested), do: clamp(requested, 1, @max_rounds_per_prompt)

  @doc "Admits the next round for a prompt and returns its round index."
  def admit_round(nil, _completed_rounds, _round_limit), do: {:error, :missing_prompt}

  def admit_round(_prompt_message_id, completed_rounds, round_limit)
      when completed_rounds >= round_limit,
      do: {:error, {:round_limit_reached, round_limit}}

  def admit_round(_prompt_message_id, completed_rounds, _round_limit),
    do: {:ok, completed_rounds + 1}

  defp clamp(value, min, max) when is_integer(value),
    do: value |> Kernel.max(min) |> Kernel.min(max)

  defp clamp(_value, _min, max), do: max
end
