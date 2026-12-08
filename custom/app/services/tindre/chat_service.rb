# Tindre answers chat customers while the conversation is pending and hands over to a human when the customer asks
# for one or Tindre has nothing in its knowledge to answer from. The answer API has no handoff flag, so this decides.
class Tindre::ChatService < Tindre::ConversationService
  WANTS_HUMAN = /menneske|kundebehandler|ekte person|snakke med noen|human/i
  # Tindre flags greetings and thanks as not_in_knowledge (no source backs them) but still answers them,
  # so a short message like these gets Tindre's answer instead of a handoff.
  SMALL_TALK = /\A(hei|hallo|heisann|hey|hi|god (morgen|dag|kveld)|takk|tusen takk|ok|okei|flott|supert|test)\b/i
  SMALL_TALK_WORDS = 6

  # After handoff the conversation is open and humans own it; Tindre stays quiet.
  def answer(message)
    respond(message.content) if conversation.pending?
  end

  # The widget only says who wrote each message, so Tindre says it when the conversation changes hands.
  # Taking over means Tindre steps back, also when the agent picks up a chat Tindre is still handling.
  def taken_over
    reply(t('taken_over', agent: conversation.assignee.available_name))
    conversation.bot_handoff! if conversation.pending?
  end

  # The widget keeps showing typing dots while a pending conversation ends on a customer message,
  # so Tindre answers whatever the customer wrote while waiting for a human.
  def handed_back
    last_reply_id = conversation.messages.outgoing.where(private: false).maximum(:id) || 0
    unanswered = conversation.messages.incoming.where(private: false, id: (last_reply_id + 1)..).pluck(:content).compact.join("\n")
    reply(t('back_to_tindre'))
    respond(unanswered) if unanswered.present?
  end

  private

  def respond(content)
    return handoff(content, 'Kunden ba om et menneske', {}) if content.match?(WANTS_HUMAN)

    result = client.answer(content.truncate(Tindre::Client::MAX_MESSAGE), thread: "chat:#{conversation.id}")
    return handoff(content, 'Tindre fant ikke svar i kunnskapen', result) if not_in_knowledge?(content, result)

    reply(result['no_answer'] && !small_talk?(content, result) ? t('no_question') : result['answer'])
    Tindre::Trace.add(conversation, 'chat', result, question: content)
  end

  def not_in_knowledge?(content, result)
    result['no_answer'] && result['no_answer_reason'] == 'not_in_knowledge' && !small_talk?(content, result)
  end

  def small_talk?(content, result)
    text = content.strip
    result['answer'].present? && text.match?(SMALL_TALK) && text.split.size <= SMALL_TALK_WORDS
  end

  def handoff(content, reason, result)
    reply(t('handoff'))
    latest = conversation.messages.incoming.where(private: false).last(3).map { |message| "• #{message.content}" }
    note("🤖 Overlevert fra Tindre\nÅrsak: #{reason}\nSiste fra kunden:\n#{latest.join("\n")}")
    conversation.add_labels(['overlevering'])
    conversation.update!(priority: :medium)
    conversation.bot_handoff!
    Tindre::Trace.add(conversation, 'chat', result, question: content, handoff: reason)
  end
end
