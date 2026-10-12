defmodule CheckMyFeed.Rules do
  @moduledoc "All rules, and the runner that turns rule results into findings."

  alias CheckMyFeed.{Finding, Rule}
  alias CheckMyFeed.Rules.{Apple, Rss2}

  def all, do: Rss2.rules() ++ Apple.rules()

  def run(%Rule{} = rule, feed) do
    case rule.check.(feed) do
      :not_applicable ->
        :not_applicable

      details ->
        for detail <- details do
          %Finding{
            rule_id: rule.id,
            standard: rule.standard,
            severity: rule.severity,
            description: rule.description,
            spec_url: rule.spec_url,
            detail: detail
          }
        end
    end
  end
end
