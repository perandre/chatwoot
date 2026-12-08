# The Tindre panel, a Dashboard App: what Tindre did in the conversation the agent has open. Chatwoot tells the page
# which conversation that is through postMessage, so the page reloads itself with the conversation in the query.
class Tindre::PanelController < ApplicationController
  KINDS = {
    'chat' => 'Chatsvar', 'triage' => 'E-posttriage', 'reply_suggestion' => 'Forslag til svar', 'summarize' => 'Oppsummering',
    'follow_up' => 'Oppfølging', 'suggest_labels' => 'Etikettforslag', 'suggest_priority' => 'Prioritetsforslag',
    'qa' => 'Kvalitetssjekk', 'learning' => 'Læring'
  }.freeze
  REASONS = { 'not_a_question' => 'ikke et spørsmål', 'navigational' => 'navigasjon', 'not_in_knowledge' => 'ikke i kunnskapen' }.freeze
  VERDICTS = { true => '✅ Følger retningslinjene', false => '⚠️ Avvik fra retningslinjene', nil => '❔ Ingen tydelig vurdering' }.freeze
  # What each kind of entry adds below Tindre's answer.
  DETAILS = {
    'chat' => ->(entry) { "Overlevert til en kundebehandler: #{entry['handoff']}" if entry['handoff'] },
    'triage' => lambda { |entry|
      "Kategori #{entry['category']}, prioritet #{entry['priority']}, " \
        "#{entry['auto_reply'] ? 'sendt automatisk' : 'utkast til kundebehandler'}\n#{entry['summary']}"
    },
    'qa' => lambda { |entry|
      suggestion = "Forslag: #{entry['suggestion']}" if entry['suggestion'].present?
      [VERDICTS[entry['follows']], *entry['findings'].map { |finding| "• #{finding}" }, suggestion].compact.join("\n")
    },
    'learning' => ->(entry) { entry['save'] ? '📚 Lagt til gjennomgang i Tindre' : 'Ingenting gjenbrukbart å lære' },
    'suggest_labels' => ->(entry) { "Etiketter: #{entry['labels'].presence&.join(', ') || 'ingen'}" },
    'suggest_priority' => ->(entry) { "Prioritet: #{entry['priority']}" }
  }.freeze

  layout false
  before_action :check_key
  helper_method :detail

  def show
    @entries = Tindre::Trace.list(params[:account], params[:conversation]) if params[:conversation].present?
  end

  private

  def check_key
    head :unauthorized unless ActiveSupport::SecurityUtils.secure_compare(params[:key].to_s, ENV.fetch('TINDRE_PANEL_KEY'))
  end

  def detail(entry)
    DETAILS[entry['kind']]&.call(entry)
  end
end
