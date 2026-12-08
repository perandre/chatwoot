# Tindre judges a rule's Captain conditions instead of Jev. Core's `perform` still gates on the feature flag and the
# transcript, keys answers by the condition's index and turns any error into "unmet"; only the question and its answer change.
module Custom::Captain::AutomationConditionService
  private

  def question(condition)
    condition['values'].first
  end

  def ask(descriptions)
    Tindre::AssistService.new(conversation: conversation).conditions(descriptions, (latest_message[:text] if message))
  rescue Tindre::Client::Error => e
    raise ::Captain::AutomationConditionService::Error, e.message
  end

  def met?(condition, answer)
    condition['filter_operator'] == 'detects' ? answer : !answer
  end
end
