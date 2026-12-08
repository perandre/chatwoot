# Tindre in the reply editor, the label and priority suggestions and automation conditions. Suggestions and summaries
# start a fresh Tindre thread for the conversation and follow-ups continue it; the other actions are one-off questions.
class Tindre::AssistService
  PROMPTS = {
    reply_suggestion: 'Her er en kundesamtale. Skriv svaret kundebehandleren skal sende kunden nå, på samme språk som kunden, ' \
                      'basert på kunnskapen din. Svar KUN med selve svaret, uten innledning.',
    summarize: 'Her er en kundesamtale. Oppsummer den for en kollega i 3–5 korte kulepunkter: hva kunden vil, hva som er gjort, ' \
               'og hva som gjenstår. Svar KUN med kulepunktene.'
  }.freeze
  PRIORITIES = %w[low medium high urgent].freeze

  pattr_initialize [:conversation!]

  def reply_suggestion
    assist(:reply_suggestion)
  end

  def summarize
    assist(:summarize)
  end

  def follow_up(message)
    result = client.answer(message, thread: assist_thread)
    Tindre::Trace.add(conversation, 'follow_up', result, question: message)
    result['answer']
  end

  # labels: [{ title:, description: }]; returns up to three of their titles, best first.
  def suggest_labels(labels)
    prompt = 'Velg 0–3 etiketter som passer denne kundesamtalen, den beste først, bare fra listen under. ' \
             "Svar KUN med gyldig JSON, uten annen tekst: {\"labels\": [\"tittel\", ...]}\n\nEtiketter:\n" \
             "#{labels.map { |label| "- #{label[:title]}#{": #{label[:description]}" if label[:description].present?}" }.join("\n")}" \
             "\n\nSamtalen:"
    result = ask(prompt)
    titles = labels.pluck(:title)
    chosen = Array(Tindre::Client.parse_json(result['answer'])['labels']).select { |title| titles.include?(title) }.uniq.first(3)
    Tindre::Trace.add(conversation, 'suggest_labels', result.merge('answer' => ''), labels: chosen)
    chosen
  end

  def suggest_priority
    prompt = "Hvor mye haster denne kundesamtalen? Svar KUN med gyldig JSON, uten annen tekst: {\"priority\": en av #{PRIORITIES.join('|')}}\n" \
             "Bruk \"urgent\" bare hvis kunden står uten tjeneste eller truer med å si opp.\n\nSamtalen:"
    result = ask(prompt)
    priority = Tindre::Client.parse_json(result['answer'])['priority']
    priority = 'medium' unless PRIORITIES.include?(priority)
    Tindre::Trace.add(conversation, 'suggest_priority', result.merge('answer' => ''), priority: priority)
    priority
  end

  # conditions: { index => description }. Anything Tindre does not clearly confirm is false. Automation conditions can
  # run on every message, so they are not traced.
  def conditions(conditions, latest_message)
    prompt = 'Svar true eller false på hvert vilkår under for denne kundesamtalen. Svar true bare når vilkåret tydelig er oppfylt. ' \
             "Svar KUN med gyldig JSON, uten annen tekst: {\"answers\": {\"<nummer>\": true|false}}\n\nVilkår:\n" \
             "#{conditions.map { |index, description| "#{index}: #{description}" }.join("\n")}" \
             "#{"\n\nVurder den siste meldingen, med samtalen som kontekst.\nSiste melding: #{latest_message}" if latest_message}" \
             "\n\nSamtalen:"
    answers = Tindre::Client.parse_json(ask(prompt)['answer'])['answers']
    answers = {} unless answers.is_a?(Hash)
    conditions.keys.index_with { |index| answers[index.to_s] == true }
  end

  private

  def assist(action)
    client.forget(assist_thread)
    result = client.answer(Tindre::Client.with_text(PROMPTS[action], transcript), thread: assist_thread)
    Tindre::Trace.add(conversation, action.to_s, result)
    result['answer']
  end

  def ask(prompt)
    client.answer(Tindre::Client.with_text(prompt, transcript))
  end

  def transcript
    @transcript ||= Tindre::Transcript.new(conversation: conversation).to_s
  end

  def assist_thread
    "assist:#{conversation.id}"
  end

  def client
    @client ||= Tindre::Client.new
  end
end
