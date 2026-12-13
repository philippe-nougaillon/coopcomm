# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fake_brevo'

# L'index et la suppression depuis l'administration sont réservés au super_admin,
# donc hors périmètre. Restent l'inscription depuis la page d'accueil, ouverte au
# public, et la désinscription par le titulaire du compte.
class NewslettersControllerTest < ActionDispatch::IntegrationTest
  include FakeBrevo

  setup do
    @account_holder = users(:administrateur_paris)
  end

  test 'un abonné se désinscrit de la newsletter depuis son compte' do
    sign_in @account_holder
    stub_brevo_unsubscription

    delete newsletters_url(email: @account_holder.email)

    assert_requested :post, "#{LIST_URL}/remove", body: { emails: [@account_holder.email] }
    assert_redirected_to user_url(@account_holder)
    assert_equal 'Utilisateur désinscrit de la newsletter.', flash[:notice]
  end

  test 'une désinscription que Brevo n’enregistre pas est signalée à l’abonné' do
    sign_in @account_holder
    stub_request(:post, "#{LIST_URL}/remove").to_timeout

    delete newsletters_url(email: @account_holder.email)

    assert_redirected_to user_url(@account_holder)
    assert_equal 'La désinscription n’a pas abouti, réessayez plus tard.', flash[:alert]
  end

  test 'l’inscription d’une adresse inédite est enregistrée' do
    stub_brevo_subscription

    get new_newsletter_url, params: { email: 'jeanne.dupont@exemple.fr' }

    assert_response :success
    assert_requested :post, CONTACTS_URL, body: hash_including(email: 'jeanne.dupont@exemple.fr')
    assert_match(/inscription a bien été effectuée/i, response.body)
  end

  test 'une adresse déjà inscrite est signalée sans être inscrite à nouveau' do
    stub_brevo_subscriber('jeanne.dupont@exemple.fr')

    get new_newsletter_url(email: 'jeanne.dupont@exemple.fr')

    assert_response :success
    assert_not_requested :post, CONTACTS_URL
    assert_match(/existe déjà une inscription/i, response.body)
  end

  test 'une inscription que Brevo n’enregistre pas est signalée au visiteur' do
    stub_request(:post, CONTACTS_URL).to_timeout

    get new_newsletter_url(email: 'jeanne.dupont@exemple.fr')

    assert_response :success
    assert_match(/inscription n’a pas abouti/i, response.body)
  end

  test 'une inscription à la newsletter est signalée en échec au visiteur quand Brevo n’est pas réglé' do
    ENV.delete('BREVO_API_KEY')

    get new_newsletter_url(email: 'jeanne.dupont@exemple.fr')

    assert_response :success
    assert_match(/inscription n’a pas abouti/i, response.body)
    assert_not_requested :any, /api\.brevo\.com/
  end

  test 'une inscription à la newsletter sans adresse renvoie à la page d’accueil' do
    get new_newsletter_url

    assert_redirected_to root_url
  end

  test 'une inscription à la newsletter avec une adresse vide renvoie à la page d’accueil sans interroger Brevo' do
    get new_newsletter_url(email: ' ')

    assert_redirected_to root_url
    assert_not_requested :any, /api\.brevo\.com/
  end
end
