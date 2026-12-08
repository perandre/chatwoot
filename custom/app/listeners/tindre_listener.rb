# Hands events in inboxes whose agent bot is Tindre to Tindre::EventJob, so a slow Tindre does not hold up the other
# listeners. Only customer messages start an answer, so Tindre's own messages never loop back.
class TindreListener < BaseListener
  def message_created(event)
    message = event.data[:message]
    return unless message.incoming? && !message.private? && message.content.present? && message.inbox.tindre_bot

    Tindre::EventJob.perform_later('message_created', message.conversation, message)
  end

  def conversation_updated(event)
    conversation = event.data[:conversation]
    changes = event.data[:changed_attributes] || {}
    return if conversation.inbox.email? || !conversation.inbox.tindre_bot

    if changes.key?('assignee_id') && conversation.assignee
      Tindre::EventJob.perform_later('taken_over', conversation)
    elsif changes['status'] == %w[open pending]
      Tindre::EventJob.perform_later('handed_back', conversation)
    end
  end

  def conversation_resolved(event)
    conversation = event.data[:conversation]
    return unless conversation.inbox.tindre_bot

    Tindre::EventJob.perform_later('resolved', conversation)
  end
end
