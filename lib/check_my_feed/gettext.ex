defmodule CheckMyFeed.Gettext do
  @moduledoc """
  Translations of the rule descriptions, finding details and rule set names
  (English, German). Callers pick the language with the `:locale` option of
  `CheckMyFeed.check/2`, `CheckMyFeed.check_probes/2` and
  `CheckMyFeed.standard_name/2`.
  """
  use Gettext.Backend, otp_app: :check_my_feed
end
