# What Tindre does in a conversation, as the inbox's Tindre agent bot.
class Tindre::ConversationService
  pattr_initialize [:conversation!]

  private

  def reply(content)
    post(content, private: false)
  end

  def note(content)
    post(content, private: true)
  end

  def post(content, private:)
    conversation.messages.create!(message_type: :outgoing, private: private, sender: conversation.inbox.tindre_bot,
                                  account_id: conversation.account_id, inbox_id: conversation.inbox_id, content: content)
  end

  # Customer-facing texts, in the account's language.
  def t(key, **)
    I18n.with_locale(conversation.account.locale) { I18n.t("tindre.#{key}", **) }
  end

  def transcript
    @transcript ||= Tindre::Transcript.new(conversation: conversation)
  end

  def client
    @client ||= Tindre::Client.new
  end
end
