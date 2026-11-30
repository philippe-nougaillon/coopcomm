# frozen_string_literal: true

class BrevoNewsletter
  API_URL = 'https://api.brevo.com/v3'
  TIMEOUT = 5
  PAGE_SIZE = 500
  REMOVAL_SIZE = 100
  BLOCKING_REASONS = {
    'hardBounces' => 'Rebond définitif (hard bounce)',
    'complaints' => 'Plainte pour spam',
    'userUnsubscription' => 'Désabonnement par le lien d’un envoi',
    'adminUnsubscription' => 'Désabonnement par un administrateur de Brevo',
    'softBounces' => 'Rebonds temporaires (soft bounces)'
  }.freeze

  Unavailable = Class.new(StandardError)

  class << self
    def configured?
      ENV['BREVO_API_KEY'].present? && ENV['BREVO_LIST_ID'].present?
    end

    def subscribe(email)
      status, = request(Net::HTTP::Post, 'contacts', email: normalize(email), listIds: [list_id], updateEnabled: true)
      success?(status)
    end

    def unsubscribe(*emails)
      emails.each_slice(REMOVAL_SIZE).all? do |slice|
        status, = request(Net::HTTP::Post, "contacts/lists/#{list_id}/contacts/remove",
                          emails: slice.map { |email| normalize(email) })
        success?(status)
      end
    end

    # nil quand Brevo n'est pas réglé ou ne répond pas
    def subscribed?(email)
      status, contact = request(Net::HTTP::Get, "contacts/#{ERB::Util.url_encode(normalize(email))}")
      return false if status == 404

      contact['listIds'].include?(list_id) if success?(status)
    end

    # nil quand Brevo n'est pas réglé ou ne répond pas
    def subscribers
      contacts = []
      loop do
        status, page = request(Net::HTTP::Get,
                               "contacts/lists/#{list_id}/contacts?limit=#{PAGE_SIZE}&offset=#{contacts.size}")
        return unless success?(status)

        contacts.concat(page['contacts'])
        break if page['contacts'].size < PAGE_SIZE
      end
      contacts.filter_map do |contact|
        next unless contact['email']

        { email: contact['email'], created_at: Time.zone.parse(contact['createdAt']), blocked: contact['emailBlacklisted'] }
      end
    end

    # {} quand Brevo ne répond pas ou ne garde aucun événement récent pour cette adresse
    def blocking(email)
      status, contact = request(Net::HTTP::Get, "contacts/#{ERB::Util.url_encode(normalize(email))}")
      return {} unless success?(status)

      events = contact['statistics'].to_h
      events = events.merge(events['unsubscriptions'].to_h)
      key, reason = BLOCKING_REASONS.find { |event, _| events[event].present? }
      return {} unless key

      { reason: reason, blocked_at: events[key].filter_map { |event| Time.zone.parse(event['eventTime'].to_s) }.max }
    end

    private

    def list_id
      ENV['BREVO_LIST_ID'].to_i
    end

    def normalize(email)
      email.to_s.strip.downcase
    end

    def success?(status)
      status.to_i.between?(200, 299)
    end

    def request(verb, path, body = nil)
      return unless configured?

      uri = URI("#{API_URL}/#{path}")
      request = verb.new(uri, 'api-key' => ENV['BREVO_API_KEY'], 'content-type' => 'application/json')
      request.body = body.to_json if body
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
        http.request(request)
      end
      [response.code.to_i, response.body.present? ? JSON.parse(response.body) : {}]
    rescue StandardError => e
      Rails.logger.warn "[Brevo] API injoignable : #{e.class} #{e.message}"
      nil
    end
  end
end
