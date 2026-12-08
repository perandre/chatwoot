# Asks the Tindre agent. Tindre keeps the dialog itself; for a `thread:` key the thread id and session token are kept in
# Redis, so the next question with the same key continues it. Without a key every question starts a fresh thread.
class Tindre::Client
  class Error < StandardError; end

  API_URL = 'https://api.tindre.app/api'.freeze
  # The answer API rejects longer messages.
  MAX_MESSAGE = 4000
  THREAD_TTL = 7.days
  NETWORK_ERRORS = [HTTParty::Error, Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError].freeze

  # Instructions first, then as much of the text as fits, keeping its most recent part.
  def self.with_text(instructions, text)
    room = MAX_MESSAGE - instructions.length - 3
    "#{instructions}\n\n#{text.length > room ? "…#{text.last(room)}" : text}"
  end

  # Tindre is a chat agent, not a JSON API: take the outermost {...} of its answer if it parses.
  def self.parse_json(answer)
    data = JSON.parse(answer.to_s[/\{.*\}/m].to_s)
    data.is_a?(Hash) ? data : {}
  rescue JSON::ParserError
    {}
  end

  # Returns Tindre's answer as a hash: answer, sources, no_answer, no_answer_reason, thread_id.
  def answer(message, thread: nil, locale: 'nb')
    stored = thread && stored_thread(thread)
    response = post_answer(message, locale, stored)
    # 404 means the thread is gone from this session; start a new one.
    response = post_answer(message, locale, nil) if response.code == 404 && stored
    raise Error, "Tindre #{response.code}: #{response.body}" unless response.success?

    result = response.parsed_response
    store_thread(thread, result['thread_id'], response.headers['x-dialog-session']) if thread
    result
  end

  def forget(thread)
    Redis::Alfred.delete(thread_key(thread))
  end

  # Knowledge created through the API is live in its Area at once, so it goes to a review Area the customer-facing
  # agent does not read; a person publishes it by moving it to a live Area in Tindre.
  def create_knowledge(question:, answer:)
    response = request(
      "#{API_URL}/knowledge",
      ENV.fetch('TINDRE_PAT'),
      name: question.truncate(199), type: 'qa', area_id: ENV.fetch('TINDRE_REVIEW_AREA_ID'),
      question: question.truncate(499), content: answer.truncate(MAX_MESSAGE - 1)
    )
    raise Error, "Tindre knowledge #{response.code}: #{response.body}" unless response.success?

    response.parsed_response
  end

  private

  def post_answer(message, locale, thread)
    body = { kind: 'message', message: message, locale: locale }
    body[:thread_id] = thread['thread_id'] if thread
    request("#{API_URL}/agents/#{ENV.fetch('TINDRE_AGENT_ID')}/answer", ENV.fetch('TINDRE_AGENT_TOKEN'), body,
            thread && { 'x-dialog-session' => thread['session'] })
  end

  def request(url, token, body, extra_headers = nil)
    headers = { 'Authorization' => "Bearer #{token}", 'Content-Type' => 'application/json' }.merge(extra_headers || {})
    HTTParty.post(url, body: body.to_json, headers: headers, timeout: 60)
  rescue *NETWORK_ERRORS => e
    raise Error, e.message
  end

  def stored_thread(thread)
    value = Redis::Alfred.get(thread_key(thread))
    value && JSON.parse(value)
  end

  def store_thread(thread, thread_id, session)
    Redis::Alfred.set(thread_key(thread), { thread_id: thread_id, session: session }.to_json, ex: THREAD_TTL.to_i)
  end

  def thread_key(thread)
    "tindre:thread:#{thread}"
  end
end
