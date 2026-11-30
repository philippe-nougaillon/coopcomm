# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fake_brevo'

class SubscribeToNewsletterJobTest < ActiveJob::TestCase
  include FakeBrevo

  test 'l’adresse est abonnée à la liste de Brevo' do
    stub_brevo_subscription

    SubscribeToNewsletterJob.perform_now('jeanne.dupont@exemple.fr')

    assert_requested :post, CONTACTS_URL, body: hash_including(email: 'jeanne.dupont@exemple.fr')
  end

  test 'un abonnement que Brevo n’enregistre pas est remis en file' do
    stub_request(:post, CONTACTS_URL).to_timeout

    assert_enqueued_with(job: SubscribeToNewsletterJob, args: ['jeanne.dupont@exemple.fr']) do
      SubscribeToNewsletterJob.perform_now('jeanne.dupont@exemple.fr')
    end
  end
end
