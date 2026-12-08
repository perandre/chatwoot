# Tindre suggests labels and priority instead of Captain's classifier. Tindre gives no score, so `probability` and
# `confidence` are nil; the dashboard reads only the titles and the priority.
module Custom::Api::V1::Accounts::Conversations::SuggestionsController
  def labels
    candidates = Current.account.labels.where.not(title: @conversation.label_list)
    return render json: { labels: [] } if candidates.empty?

    titles = assist.suggest_labels(candidates.map { |label| { title: label.title, description: label.description } })
    render json: { labels: titles.map { |title| { title: title, probability: nil } } }
  end

  def priority
    render json: { priority: assist.suggest_priority, confidence: nil }
  end

  private

  def assist
    Tindre::AssistService.new(conversation: @conversation)
  end
end
