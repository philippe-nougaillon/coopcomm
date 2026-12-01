# frozen_string_literal: true

require 'application_system_test_case'
require_relative '../../support/fake_brevo'

class UserFlowOnNewslettersTest < ApplicationSystemTestCase
  include FakeBrevo

  test "En tant que visiteur non connecté, je veux m'inscrire à la newsletter avec une adresse qui contient un « + »" do
    stub_brevo_subscription
    visit welcome_path

    fill_in 'Entrez votre adresse email', with: 'jeanne+essai@exemple.fr'
    cliquer_bouton "JE M'INSCRIS"

    assert_text 'Votre inscription a bien été effectuée.'
    assert_requested :post, CONTACTS_URL, body: hash_including(email: 'jeanne+essai@exemple.fr')
  end
end
