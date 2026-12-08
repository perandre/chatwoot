module Custom::Inbox
  # The inbox's active agent bot when it is Tindre: an agent bot whose bot_config has a `tindre` section (team ids per
  # email category, categories Tindre answers itself). It has no outgoing_url, so core sends it no webhooks.
  def tindre_bot
    bot = agent_bot if agent_bot_inbox&.active?
    bot if bot&.bot_config&.key?('tindre')
  end
end
