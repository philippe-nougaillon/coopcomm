# frozen_string_literal: true

require 'application_system_test_case'
require_relative '../../support/fake_brevo'

class AdminFlowOnNewslettersTest < ApplicationSystemTestCase
  include FakeBrevo

  setup do
    @admin = users(:administrateur_paris)
    login(@admin)
    fermer_notification
  end

  test "En tant qu'administrateur abonné à la newsletter, je veux m'en désinscrire depuis ma fiche" do
    unsubscribed = false
    stub_request(:get, brevo_contact_url(@admin.email)).to_return do
      unsubscribed ? { status: 404, body: '{}' } : { status: 200, body: file_fixture('responseBrevoContact.json').read }
    end
    stub_request(:post, "#{LIST_URL}/remove").to_return do
      unsubscribed = true
      { status: 201, body: '{}' }
    end
    visit user_path(@admin)

    accept_confirm 'Se désinscrire de la newsletter de CoopComm ?' do
      cliquer_lien 'Se désinscrire de la newsletter'
    end

    assert_notification 'Utilisateur désinscrit de la newsletter.'
    assert_current_path user_path(@admin)
    assert_no_link 'Se désinscrire de la newsletter'
    assert_requested :post, "#{LIST_URL}/remove", body: { emails: [@admin.email] }
  end
end
