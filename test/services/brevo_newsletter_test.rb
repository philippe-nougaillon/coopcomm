# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fake_brevo'

class BrevoNewsletterTest < ActiveSupport::TestCase
  include FakeBrevo

  # ==================== TESTS CRITIQUES ====================
  # La newsletter décore la page d'accueil, l'inscription et la fiche de chaque
  # utilisateur : aucune défaillance de Brevo ne doit remonter jusqu'à eux.

  test 'une API Brevo injoignable ne lève pas d’exception (critique)' do
    stub_request(:any, /api\.brevo\.com/).to_timeout

    assert_not BrevoNewsletter.subscribe('jeanne.dupont@exemple.fr')
    assert_not BrevoNewsletter.unsubscribe('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribers
    assert_empty BrevoNewsletter.blocking('jeanne.dupont@exemple.fr')
  end

  test 'une réponse en erreur de Brevo ne lève pas d’exception (critique)' do
    stub_request(:any, /api\.brevo\.com/).to_return(status: 500, body: 'boom')

    assert_not BrevoNewsletter.subscribe('jeanne.dupont@exemple.fr')
    assert_not BrevoNewsletter.unsubscribe('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribers
    assert_empty BrevoNewsletter.blocking('jeanne.dupont@exemple.fr')
  end

  test 'un corps de réponse illisible de Brevo ne lève pas d’exception (critique)' do
    stub_request(:any, /api\.brevo\.com/).to_return(status: 200, body: 'pas du json')

    assert_nil BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribers
    assert_empty BrevoNewsletter.blocking('jeanne.dupont@exemple.fr')
  end

  test 'une clé d’API refusée par Brevo ne lève pas d’exception (critique)' do
    stub_request(:any, /api\.brevo\.com/).to_return(status: 401, body: '{"code":"unauthorized","message":"Key not found"}')

    assert_not BrevoNewsletter.subscribe('jeanne.dupont@exemple.fr')
    assert_not BrevoNewsletter.unsubscribe('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribers
    assert_empty BrevoNewsletter.blocking('jeanne.dupont@exemple.fr')
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'Brevo est réglé quand la clé d’API et la liste sont posées' do
    assert_predicate BrevoNewsletter, :configured?
  end

  test 'Brevo n’est pas réglé sans clé d’API' do
    ENV['BREVO_API_KEY'] = ''

    assert_not_predicate BrevoNewsletter, :configured?
  end

  test 'Brevo n’est pas réglé sans identifiant de liste' do
    ENV.delete('BREVO_LIST_ID')

    assert_not_predicate BrevoNewsletter, :configured?
  end

  test 'sans clé d’API, aucune requête ne part vers Brevo' do
    ENV.delete('BREVO_API_KEY')

    assert_not BrevoNewsletter.subscribe('jeanne.dupont@exemple.fr')
    assert_not BrevoNewsletter.unsubscribe('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
    assert_nil BrevoNewsletter.subscribers
    assert_not_requested :any, /api\.brevo\.com/
  end

  test 'une adresse est ajoutée à la liste de Brevo, en minuscules et sans espace autour' do
    stub_brevo_subscription

    assert BrevoNewsletter.subscribe(' Jeanne.Dupont@Exemple.fr ')
    assert_requested :post, CONTACTS_URL,
                     body: { email: 'jeanne.dupont@exemple.fr', listIds: [LIST_ID], updateEnabled: true }
  end

  test 'la clé d’API est transmise à Brevo dans l’en-tête api-key' do
    stub_brevo_subscription

    BrevoNewsletter.subscribe('jeanne.dupont@exemple.fr')

    assert_requested :post, CONTACTS_URL, headers: { 'api-key' => 'cle-brevo-de-test' }
  end

  test 'un contact déjà connu de Brevo est abonné lui aussi' do
    stub_request(:post, CONTACTS_URL).to_return(status: 204)

    assert BrevoNewsletter.subscribe('jeanne.dupont@exemple.fr')
  end

  test 'une adresse refusée par Brevo n’est pas abonnée' do
    stub_request(:post, CONTACTS_URL)
      .to_return(status: 400, body: '{"code":"invalid_parameter","message":"Invalid email address"}')

    assert_not BrevoNewsletter.subscribe('jeanne dupont@exemple.fr')
  end

  test 'une adresse est retirée de la liste de Brevo' do
    stub_brevo_unsubscription

    assert BrevoNewsletter.unsubscribe('Jeanne.Dupont@exemple.fr')
    assert_requested :post, "#{LIST_URL}/remove", body: { emails: ['jeanne.dupont@exemple.fr'] }
  end

  test 'plusieurs adresses sont retirées de la liste de Brevo en un seul appel' do
    stub_brevo_unsubscription

    assert BrevoNewsletter.unsubscribe('Jeanne.Dupont@exemple.fr', 'paul.martin@exemple.fr')
    assert_requested :post, "#{LIST_URL}/remove",
                     body: { emails: ['jeanne.dupont@exemple.fr', 'paul.martin@exemple.fr'] }, times: 1
  end

  test 'au-delà de cent adresses, le retrait part en plusieurs appels' do
    stub_brevo_unsubscription

    assert BrevoNewsletter.unsubscribe(*Array.new(101) { |rank| "abonne#{rank}@exemple.fr" })
    assert_requested :post, "#{LIST_URL}/remove", times: 2
  end

  test 'un retrait refusé par Brevo est signalé' do
    stub_request(:post, "#{LIST_URL}/remove")
      .to_return(status: 400, body: '{"code":"invalid_parameter","message":"Contact already removed from list"}')

    assert_not BrevoNewsletter.unsubscribe('jeanne.dupont@exemple.fr')
  end

  test 'une adresse présente dans la liste de Brevo est abonnée' do
    stub_brevo_subscriber('jeanne+essai@exemple.fr')

    assert BrevoNewsletter.subscribed?('Jeanne+Essai@exemple.fr')
  end

  test 'un contact de Brevo absent de la liste n’est pas abonné' do
    stub_request(:get, brevo_contact_url('jeanne.dupont@exemple.fr')).to_return(status: 200, body: '{"listIds":[3]}')

    assert_equal false, BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
  end

  test 'une adresse inconnue de Brevo n’est pas abonnée' do
    stub_request(:get, brevo_contact_url('jeanne.dupont@exemple.fr')).to_return(status: 404, body: '{"code":"document_not_found"}')

    assert_equal false, BrevoNewsletter.subscribed?('jeanne.dupont@exemple.fr')
  end

  test 'les abonnés de la liste sont rendus avec leur adresse, la date de création de leur contact et leur blocage, sans les contacts sans adresse' do
    stub_brevo_subscribers

    assert_equal [{ email: 'zoe.martin@exemple.fr', created_at: Time.zone.local(2026, 3, 2, 9, 30), blocked: false },
                  { email: 'albert.durand@exemple.fr', created_at: Time.zone.local(2026, 1, 15, 14, 0), blocked: true }],
                 BrevoNewsletter.subscribers
  end

  test 'une liste plus longue qu’une page est lue page après page' do
    first_page = Array.new(500) { |rank| { email: "abonne#{rank}@exemple.fr", createdAt: '2026-03-02T09:30:00.000+01:00' } }
    stub_request(:get, LIST_URL).with(query: { limit: '500', offset: '0' })
                                .to_return(status: 200, body: { contacts: first_page }.to_json)
    stub_request(:get, LIST_URL).with(query: { limit: '500', offset: '500' })
                                .to_return(status: 200, body: file_fixture('responseBrevoListContacts.json').read)

    emails = BrevoNewsletter.subscribers.pluck(:email)

    assert_equal 502, emails.size
    assert_equal %w[abonne0@exemple.fr albert.durand@exemple.fr], [emails.first, emails.last]
  end

  test 'une adresse bloquée après un rebond définitif en porte la raison et la date, même si elle a aussi rebondi temporairement' do
    stub_request(:get, brevo_contact_url('albert.durand@exemple.fr'))
      .to_return(status: 200, body: file_fixture('responseBrevoContactHardBounce.json').read)

    assert_equal({ reason: 'Rebond définitif (hard bounce)', blocked_at: Time.zone.local(2026, 3, 2, 9, 30) },
                 BrevoNewsletter.blocking('Albert.Durand@exemple.fr'))
  end

  test 'une adresse désabonnée par le lien d’un envoi en porte la raison et la date du dernier désabonnement' do
    unsubscriptions = { userUnsubscription: [{ campaignId: 12, eventTime: '2026-02-10T08:00:00.000+01:00' },
                                             { campaignId: 14, eventTime: '2026-04-01T10:00:00.000+02:00' }] }
    stub_request(:get, brevo_contact_url('albert.durand@exemple.fr'))
      .to_return(status: 200, body: { listIds: [LIST_ID], statistics: { unsubscriptions: unsubscriptions } }.to_json)

    assert_equal({ reason: 'Désabonnement par le lien d’un envoi', blocked_at: Time.zone.local(2026, 4, 1, 10, 0) },
                 BrevoNewsletter.blocking('albert.durand@exemple.fr'))
  end

  test 'une adresse bloquée sans événement récent chez Brevo n’a pas de raison' do
    stub_request(:get, brevo_contact_url('albert.durand@exemple.fr'))
      .to_return(status: 200, body: { listIds: [LIST_ID], statistics: { hardBounces: [], unsubscriptions: {} } }.to_json)

    assert_empty BrevoNewsletter.blocking('albert.durand@exemple.fr')
  end
end
