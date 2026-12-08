# A conversation as Tindre reads it: its public messages, each saying who wrote it, so checks can look at what the
# human agents said.
class Tindre::Transcript
  pattr_initialize [:conversation!]

  def to_s
    messages.filter_map { |message| "#{speaker(message)}: #{message.content}" if message.content.present? }.join("\n\n")
  end

  def human_replied?
    messages.any? { |message| message.outgoing? && message.sender_type == 'User' }
  end

  private

  def messages
    @messages ||= conversation.messages.where(private: false, message_type: %i[incoming outgoing]).order(:created_at).to_a
  end

  def speaker(message)
    return 'Kunde' if message.incoming?

    message.sender_type == 'User' ? 'Kundebehandler' : 'Tindre'
  end
end
