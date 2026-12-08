# What Tindre did in a conversation, newest first, for the Tindre panel. The parsed result of a JSON answer goes in
# `extra`, so the panel does not show Tindre's raw JSON; checks and suggestions leave `question` empty.
class Tindre::Trace
  LIMIT = 50
  TTL = 30.days

  def self.add(conversation, kind, result, question: '', **extra)
    key = key(conversation.account_id, conversation.display_id)
    entry = {
      at: Time.current.iso8601, kind: kind, question: question.truncate(600), answer: result['answer'].to_s.truncate(1200),
      sources: result['sources'] || [], no_answer_reason: result['no_answer_reason'], **extra
    }
    Redis::Alfred.with do |redis|
      redis.lpush(key, entry.to_json)
      redis.ltrim(key, 0, LIMIT - 1)
      redis.expire(key, TTL.to_i)
    end
  end

  def self.list(account_id, display_id)
    Redis::Alfred.lrange(key(account_id, display_id)).map { |entry| JSON.parse(entry) }
  end

  def self.key(account_id, display_id)
    "tindre:trace:#{account_id}:#{display_id}"
  end
end
