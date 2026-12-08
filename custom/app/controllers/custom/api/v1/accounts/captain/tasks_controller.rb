# The reply editor's "Suggest a reply", "Summarize" and follow-ups ask Tindre instead of Captain's LLM.
module Custom::Api::V1::Accounts::Captain::TasksController
  def reply_suggestion
    render_tindre(&:reply_suggestion)
  end

  def summarize
    render_tindre(&:summarize)
  end

  def follow_up
    render_tindre { |assist| assist.follow_up(params[:message]) }
  end

  private

  def render_tindre
    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_display_id])
    message = yield Tindre::AssistService.new(conversation: conversation)
    render_result({ message: message, follow_up_context: { 'source' => 'tindre' } })
  rescue Tindre::Client::Error => e
    render_result({ error: e.message })
  end
end
