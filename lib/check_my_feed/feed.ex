defmodule CheckMyFeed.Feed do
  @moduledoc """
  A parsed feed plus small helpers for walking Quinn's node tree
  (`%{name: atom, attr: keyword, value: [node | binary]}`).
  """

  defstruct [:root, :channel, items: []]

  @type node_t :: %{name: atom(), attr: keyword(), value: list()}
  @type t :: %__MODULE__{root: node_t() | nil, channel: node_t() | nil, items: [node_t()]}

  def parse(xml) do
    case Quinn.parse(xml) do
      [root | _] when is_map(root) ->
        channel = child(root, :channel)
        items = if channel, do: children(channel, :item), else: []
        {:ok, %__MODULE__{root: root, channel: channel, items: items}}

      other ->
        {:error, {:invalid_xml, {:no_root_element, other}}}
    end
  catch
    :exit, {:fatal, reason} -> {:error, {:invalid_xml, reason}}
  end

  def children(%{value: value}, name) do
    Enum.filter(value, &(is_map(&1) and &1.name == name))
  end

  def child(node, name), do: node |> children(name) |> List.first()

  def attr(nil, _key), do: nil
  def attr(%{attr: attr}, key), do: Keyword.get(attr, key)

  @doc "Trimmed text content of a node, or `nil` if there is none."
  def text(nil), do: nil

  def text(%{value: value}) do
    value
    |> Enum.filter(&is_binary/1)
    |> Enum.join()
    |> String.trim()
    |> case do
      "" -> nil
      text -> text
    end
  end
end
