# frozen_string_literal: true

# Pose la clé et la liste lues par BrevoNewsletter, les retire ensuite, et simule
# les réponses de l'API : sans elles la newsletter est cachée et aucune requête ne part.
# Par défaut aucune adresse n'est connue de Brevo ; un test qui en veut une abonnée la stube.
module FakeBrevo
  LIST_ID = 7
  CONTACTS_URL = 'https://api.brevo.com/v3/contacts'
  LIST_URL = "#{CONTACTS_URL}/lists/#{LIST_ID}/contacts".freeze

  def self.included(base)
    base.setup do
      ENV['BREVO_API_KEY'] = 'cle-brevo-de-test'
      ENV['BREVO_LIST_ID'] = LIST_ID.to_s
      stub_request(:get, %r{\A#{CONTACTS_URL}/[^/]+\z}).to_return(status: 404, body: '{"code":"document_not_found"}')
    end

    base.teardown do
      ENV.delete('BREVO_API_KEY')
      ENV.delete('BREVO_LIST_ID')
    end
  end

  def brevo_contact_url(email)
    "#{CONTACTS_URL}/#{ERB::Util.url_encode(email)}"
  end

  def stub_brevo_subscriber(email)
    stub_request(:get, brevo_contact_url(email))
      .to_return(status: 200, body: file_fixture('responseBrevoContact.json').read)
  end

  def stub_brevo_subscription
    stub_request(:post, CONTACTS_URL).to_return(status: 201, body: '{"id":42}')
  end

  def stub_brevo_unsubscription
    stub_request(:post, "#{LIST_URL}/remove").to_return(status: 201, body: '{"contacts":{"success":[],"failure":[]}}')
  end

  def stub_brevo_subscribers
    stub_request(:get, LIST_URL).with(query: { limit: '500', offset: '0' })
                                .to_return(status: 200, body: file_fixture('responseBrevoListContacts.json').read)
  end
end
