# frozen_string_literal: true

require 'application_system_test_case'

class AdminFlowOnNewslettersTest < ApplicationSystemTestCase
  setup do
    @admin = users(:administrateur_paris)
    login(@admin)
    fermer_notification
  end

  test "En tant qu'administrateur abonné à la newsletter, je veux m'en désinscrire depuis ma fiche" do
    newsletter = newsletters(:paris_admin_account)
    visit user_path(@admin)

    accept_confirm 'Se désinscrire de la newsletter de CoopComm ?' do
      cliquer_lien 'Se désinscrire de la newsletter'
    end

    assert_notification 'Utilisateur désinscrit de la newsletter.'
    assert_current_path user_path(@admin)
    assert_no_link 'Se désinscrire de la newsletter'
    assert_nil Newsletter.find_by(id: newsletter.id)
  end
end
