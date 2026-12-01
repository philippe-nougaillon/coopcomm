# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fake_brevo'

class OnCreateNewsletterTest < ActionDispatch::IntegrationTest
  include FakeBrevo

  test "le mail de confirmation d'inscription à la newsletter est mis en file lorsqu'un utilisateur s'inscrit" do
    stub_brevo_subscription

    assert_enqueued_with(job: NotifConfirmEmailNewsletterJob, args: ['manual@aikku.eu']) do
      get new_newsletter_path, params: { email: 'manual@aikku.eu' }
    end
  end

  test "aucun mail de confirmation n'est mis en file pour une adresse déjà inscrite à la newsletter" do
    stub_brevo_subscriber('manual@aikku.eu')

    assert_no_enqueued_jobs only: NotifConfirmEmailNewsletterJob do
      get new_newsletter_path, params: { email: 'manual@aikku.eu' }
    end
  end

  test "aucun mail de confirmation n'est mis en file quand Brevo n'enregistre pas l'inscription" do
    stub_request(:post, FakeBrevo::CONTACTS_URL).to_timeout

    assert_no_enqueued_jobs only: NotifConfirmEmailNewsletterJob do
      get new_newsletter_path, params: { email: 'manual@aikku.eu' }
    end
  end
end
