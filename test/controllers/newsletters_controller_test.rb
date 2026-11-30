# frozen_string_literal: true

require 'test_helper'

# L'index et la suppression depuis l'administration sont réservés au super_admin,
# donc hors périmètre. Restent l'inscription depuis la page d'accueil, ouverte au
# public, et la désinscription par le titulaire du compte.
class NewslettersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @newsletter = newsletters(:bond)
    @account_holder = users(:administrateur_paris)
  end

  test 'un abonné se désinscrit de la newsletter depuis son compte' do
    sign_in @account_holder

    assert_difference('Newsletter.count', -1) do
      delete newsletter_url(newsletters(:paris_admin_account))
    end

    assert_redirected_to user_url(@account_holder)
  end

  test 'un identifiant d’inscription inconnu redirige sans planter' do
    sign_in @account_holder

    assert_no_difference('Newsletter.count') do
      delete newsletter_url(id: 0)
    end

    assert_redirected_to root_path
  end

  test 'l’inscription d’une adresse inédite est enregistrée' do
    assert_difference('Newsletter.count') do
      get new_newsletter_url, params: { email: "autre-#{@newsletter.email}" }
    end

    assert_response :success
  end

  test 'une adresse déjà inscrite est signalée sans créer de doublon' do
    assert_no_difference('Newsletter.count') do
      get new_newsletter_url(email: @newsletter.email)
    end

    assert_response :success
    assert_match(/existe déjà une inscription/i, response.body)
  end
end
