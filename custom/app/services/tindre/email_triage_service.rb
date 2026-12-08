# Tindre sorts a new customer email, then a human team takes over. Only categories in the bot's
# `auto_reply_categories` are answered straight away, and only when Tindre found the answer in its knowledge;
# Chatwoot sends that answer through the inbox's SMTP like any other reply.
class Tindre::EmailTriageService < Tindre::ConversationService
  CATEGORIES = %w[faktura abonnement nummerflytt esim teknisk annet].freeze
  PRIORITIES = Tindre::AssistService::PRIORITIES

  def perform(message)
    return unless conversation.pending?

    result = client.answer(prompt(message))
    triage = parse(result['answer'])
    triage[:auto_reply] = config['auto_reply_categories'].include?(triage[:category]) && !result['no_answer']

    post_draft(triage)
    hand_to_team(triage)
    Tindre::Trace.add(conversation, 'triage', result.merge('answer' => triage[:draft]),
                      question: "#{subject}\n\n#{message.content}", **triage.slice(:category, :priority, :summary, :auto_reply))
  end

  private

  def hand_to_team(triage)
    conversation.add_labels([triage[:category], triage[:auto_reply] ? 'tindre-autosvar' : 'tindre-utkast'])
    conversation.update!(priority: triage[:priority], team_id: config['teams'][triage[:category]])
    conversation.bot_handoff!
  end

  # The draft as a note for a human to send, or sent straight away with a note saying so.
  def post_draft(triage)
    heading = "🤖 **Tindre-triage:** #{triage[:category]}, prioritet #{triage[:priority]}\n#{triage[:summary]}"
    return note("#{heading}\n\n✍️ **Utkast til svar** (sjekk og send selv):\n\n#{triage[:draft]}") unless triage[:auto_reply]

    reply("#{t('ai_notice')}\n\n#{triage[:draft]}")
    note("#{heading}\n\n📨 **Sendt automatisk** (temaet #{triage[:category]} besvares av Tindre). Se over svaret over.")
  end

  def config
    conversation.inbox.tindre_bot.bot_config['tindre']
  end

  def subject
    conversation.additional_attributes['mail_subject'].presence || '(uten emne)'
  end

  # The sender lets Tindre look the customer up through its connector tools.
  def prompt(message)
    contact = conversation.contact
    head = <<~PROMPT
      Du får en e-post fra en kunde. Ikke svar kunden direkte. Svar KUN med gyldig JSON, uten annen tekst:
      {"category": en av #{CATEGORIES.join('|')}, "priority": en av #{PRIORITIES.join('|')}, "summary": én setning om hva kunden vil, "draft": et ferdig svar til kunden på norsk, basert på kunnskapen din}
      Bruk "urgent" bare hvis kunden står uten tjeneste eller truer med å si opp. Slå opp kunden med verktøyene dine når det hjelper.

      Fra: #{contact.name.presence || '(uten navn)'} <#{contact.email.presence || 'uten e-post'}>
      Emne: #{subject}

    PROMPT
    # The new message is at the top of an email; quoted replies come last.
    head + message.content.truncate(Tindre::Client::MAX_MESSAGE - head.length - 1)
  end

  # Take what parses, and fall back to Tindre's answer as the draft.
  def parse(answer)
    data = Tindre::Client.parse_json(answer)
    {
      category: CATEGORIES.include?(data['category']) ? data['category'] : 'annet',
      priority: PRIORITIES.include?(data['priority']) ? data['priority'] : 'medium',
      summary: data['summary'].presence || 'Tindre ga ingen oppsummering.',
      draft: data['draft'].presence || answer
    }
  end
end
