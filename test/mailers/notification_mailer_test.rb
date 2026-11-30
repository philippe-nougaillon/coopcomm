# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fake_brevo'

class NotificationMailerTest < ActionMailer::TestCase
  include FakeBrevo

  test 'le mail de cotation envoyée est adressé au destinataire, met en copie son émetteur, cite la référence de la cotation et joint son PDF' do
    cotation = cotations(:cotation_paris)
    mail = NotificationMailer.cotation_envoyee(cotation, 'client@example.com', 'emetteur@example.com')

    assert_equal ['client@example.com'], mail.to
    assert_equal ['emetteur@example.com'], mail.cc
    assert_equal '[COOPCOMM] Votre cotation', mail.subject

    body = (mail.html_part || mail).body.to_s
    assert_match cotation.ref, body

    assert_equal 1, mail.attachments.size
    attachment = mail.attachments.first
    assert_equal cotation.pdf_filename, attachment.filename
    assert_equal 'application/pdf', attachment.mime_type
  end

  test 'le mail de cotation envoyée ne met personne en copie sans adresse de copie' do
    cotation = cotations(:cotation_paris)
    mail = NotificationMailer.cotation_envoyee(cotation, 'client@example.com')

    assert_nil mail.cc
  end

  test 'l’avis d’inscription confirmée part de MAIL_FROM vers les super-administrateurs' do
    previous = ENV.fetch('SUPER_ADMIN', nil)
    ENV['SUPER_ADMIN'] = 'super-admin@example.test,autre-super-admin@example.test'

    mail = NotificationMailer.sign_up_confirmed(users(:administrateur_paris))

    assert_equal ENV.fetch('MAIL_FROM'), mail[:from].value
    assert_equal ['super-admin@example.test', 'autre-super-admin@example.test'], mail.to
    assert_equal '[COOPCOMM] Nouvel utilisateur confirmé', mail.subject
  ensure
    ENV['SUPER_ADMIN'] = previous
  end

  test 'l’avis d’inscription confirmée reprend ce que l’inscrit a saisi et mène aux statistiques' do
    signed_up_user = users(:administrateur_paris)
    stub_brevo_subscriber(signed_up_user.email)
    mail = NotificationMailer.sign_up_confirmed(signed_up_user)

    body = Nokogiri::HTML((mail.html_part || mail).body.to_s).at_css('.email-body')
    assert_equal ['Prénom', signed_up_user.prénom, 'Nom', signed_up_user.nom, 'Email', signed_up_user.email,
                  'Organisation', 'Mairie de Paris', 'Services', 'Informatique, Service_Paris, Technique',
                  'Newsletter', 'Inscrit(e)'], body.css('td').map { |cell| cell.text.squish }
    assert_equal 'http://www.example.com/admin/stats', body.at_css('a')['href']
  end

  test 'l’avis d’inscription confirmée dit quand l’inscrit n’est pas inscrit à la newsletter' do
    mail = NotificationMailer.sign_up_confirmed(users(:bond))

    body = Nokogiri::HTML((mail.html_part || mail).body.to_s).at_css('.email-body')
    assert_equal 'Non inscrit(e)', body.css('td').last.text.squish
  end

  test 'l’avis d’inscription confirmée dit quand Brevo n’a pas répondu sur la newsletter' do
    stub_request(:get, brevo_contact_url(users(:bond).email)).to_timeout
    mail = NotificationMailer.sign_up_confirmed(users(:bond))

    body = Nokogiri::HTML((mail.html_part || mail).body.to_s).at_css('.email-body')
    assert_equal ['Newsletter', 'Brevo n’a pas répondu'], body.css('td').map { |cell| cell.text.squish }.last(2)
  end

  test 'l’avis d’inscription confirmée ne parle pas de la newsletter quand Brevo n’est pas réglé' do
    ENV.delete('BREVO_API_KEY')
    mail = NotificationMailer.sign_up_confirmed(users(:bond))

    body = Nokogiri::HTML((mail.html_part || mail).body.to_s).at_css('.email-body')
    assert_not_includes body.css('td').map { |cell| cell.text.squish }, 'Newsletter'
  end
end
