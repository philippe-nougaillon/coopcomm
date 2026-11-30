# frozen_string_literal: true

require 'test_helper'

class SignUpConfirmedNotificationJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  setup do
    @signed_up_user = users(:administrateur_paris)
    @super_admin = ENV.fetch('SUPER_ADMIN', nil)
    ENV['SUPER_ADMIN'] = 'super-admin@example.test,autre-super-admin@example.test'
  end

  teardown do
    ENV['SUPER_ADMIN'] = @super_admin
  end

  test 'l’avis d’inscription confirmée est envoyé aux seuls super-administrateurs' do
    assert_emails 1 do
      SignUpConfirmedNotificationJob.perform_now(@signed_up_user)
    end

    mail = ActionMailer::Base.deliveries.last
    assert_equal ['super-admin@example.test', 'autre-super-admin@example.test'], mail.to
    assert_nil mail.cc
    assert_nil mail.bcc
  end

  test 'aucun avis d’inscription confirmée ne part quand la variable SUPER_ADMIN est vide' do
    ENV['SUPER_ADMIN'] = ''

    assert_no_emails do
      SignUpConfirmedNotificationJob.perform_now(@signed_up_user)
    end
  end

  test 'aucun mail log n’est créé pour l’avis d’inscription confirmée' do
    assert_no_difference -> { MailLog.count } do
      SignUpConfirmedNotificationJob.perform_now(@signed_up_user)
    end
  end
end
