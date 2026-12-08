# When a human answered, the resolved conversation is checked against the guidelines and the human's answer is offered
# back to Tindre as knowledge. Both ask in fresh Tindre threads, never the customer's, and one failing does not stop the other.
class Tindre::ResolvedReviewService < Tindre::ConversationService
  QA_PROMPT = <<~PROMPT.chomp.freeze
    Du kvalitetssjekker en avsluttet kundesamtale. Ikke svar kunden. Vurder bare svarene fra «Kundebehandler»: \
    følger de retningslinjene og kunnskapen din? Svar KUN med gyldig JSON, uten annen tekst:
    {"follows": true|false, "findings": [korte funn, tom liste hvis alt er i orden], \
    "suggestion": én setning om hva kundebehandleren kan gjøre bedre, eller tom streng}
  PROMPT
  LEARN_PROMPT = <<~PROMPT.chomp.freeze
    En kundebehandler har løst denne kundesamtalen. Ikke svar kunden. Gjør svaret fra «Kundebehandler» om til \
    et gjenbrukbart spørsmål og svar for kunnskapsbasen. Sett "save" til false hvis svaret bare gjelder denne kunden \
    (personopplysninger, kontoforhold, en enkeltsak), hvis det ikke er noe gjenbrukbart, eller hvis kunnskapen din allerede dekker det. \
    Svar KUN med gyldig JSON, uten annen tekst:
    {"save": true|false, "question": spørsmålet slik en kunde ville stilt det, "answer": et generelt svar uten personopplysninger}
  PROMPT
  NOTHING_TO_CHECK = '🧭 **Tindre-kvalitetssjekk:** Tindre fant ingen retningslinjer eller kunnskap å sjekke svarene mot.'.freeze
  VERDICTS = { true => '✅ Følger retningslinjene', false => '⚠️ Avvik fra retningslinjene', nil => '❔ Tindre ga ikke et tydelig svar' }.freeze

  def perform
    return unless transcript.human_replied?

    %i[check_standards learn].each do |check|
      send(check)
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: conversation.account).capture_exception
    end
  end

  private

  def check_standards
    result = ask(QA_PROMPT)
    check = verdict(result)
    note(result['no_answer'] ? NOTHING_TO_CHECK : check_note(result, check))
    conversation.add_labels(['avvik']) if check[:follows] == false
    Tindre::Trace.add(conversation, 'qa', result.merge('answer' => check[:follows].nil? ? result['answer'] : ''), **check)
  end

  # follows is nil when Tindre had nothing to check against or gave no clear verdict.
  def verdict(result)
    data = Tindre::Client.parse_json(result['answer'])
    {
      follows: (data['follows'] if !result['no_answer'] && [true, false].include?(data['follows'])),
      findings: Array(data['findings']).map(&:to_s),
      suggestion: data['suggestion'].is_a?(String) ? data['suggestion'] : ''
    }
  end

  def check_note(result, check)
    lines = ["🧭 **Tindre-kvalitetssjekk:** #{VERDICTS[check[:follows]]}"]
    lines << result['answer'] if check[:follows].nil?
    lines.push('', '**Funn:**', *check[:findings].map { |finding| "• #{finding}" }) if check[:findings].any?
    lines.push('', "**Forslag:** #{check[:suggestion]}") if check[:suggestion].present?
    sources = Array(result['sources']).map { |source| "• #{source['title']} — #{source['url']}" }
    lines.push('', '**Kilder:**', *sources) if sources.any?
    lines.join("\n")
  end

  def learn
    result = ask(LEARN_PROMPT)
    data = Tindre::Client.parse_json(result['answer'])
    question = data['question'] if data['save'] == true && [data['question'], data['answer']].all? { |text| text.is_a?(String) && text.present? }
    return Tindre::Trace.add(conversation, 'learning', result.merge('answer' => ''), save: false, knowledge_id: nil) unless question

    knowledge = client.create_knowledge(question: question, answer: data['answer'])
    note("📚 **Tindre lærer:** forslag til ny kunnskap lagt til gjennomgang i Tindre\n\n**Spørsmål:** #{question}")
    Tindre::Trace.add(conversation, 'learning', result.merge('answer' => data['answer']),
                      question: question, save: true, knowledge_id: knowledge['id'])
  end

  def ask(prompt)
    client.answer(Tindre::Client.with_text(prompt, transcript.to_s))
  end
end
