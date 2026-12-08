# Not retried: a retry could send the customer a second answer.
class Tindre::EventJob < ApplicationJob
  queue_as :medium

  def perform(event, conversation, message = nil)
    case event
    when 'message_created'
      conversation.inbox.email? ? Tindre::EmailTriageService.new(conversation: conversation).perform(message) : chat(conversation).answer(message)
    when 'taken_over' then chat(conversation).taken_over
    when 'handed_back' then chat(conversation).handed_back
    when 'resolved' then Tindre::ResolvedReviewService.new(conversation: conversation).perform
    end
  rescue Tindre::Client::Error => e
    ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
  end

  private

  def chat(conversation)
    Tindre::ChatService.new(conversation: conversation)
  end
end
