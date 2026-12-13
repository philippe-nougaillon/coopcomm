# frozen_string_literal: true

require 'test_helper'
require 'rake'
require_relative '../support/fake_brevo'

class NewsletterPushToBrevoTest < ActiveSupport::TestCase
  include FakeBrevo

  setup do
    @rake = Rake::Application.new
    Rake.application = @rake
    Rake::Task.define_task(:environment)
    load Rails.root.join('lib/tasks/newsletter.rake')

    ActiveRecord::Base.connection.execute('DELETE FROM newsletters')
    ActiveRecord::Base.connection.execute(<<~SQL.squish)
      INSERT INTO newsletters (email, created_at, updated_at)
      VALUES ('zoe.martin@exemple.fr', '2026-03-02', '2026-03-02'),
             ('', '2026-03-02', '2026-03-02'),
             ('albert.durand@exemple.fr', '2026-01-15', '2026-01-15')
    SQL
  end

  teardown do
    Rake.application = nil
  end

  test 'chaque adresse de la table newsletters est poussée vers la liste de Brevo' do
    stub_brevo_subscription

    assert_output("2 adresse(s) sur 2 poussée(s) vers Brevo.\n") { @rake['newsletter:push_to_brevo'].invoke }

    assert_requested :post, CONTACTS_URL, body: hash_including(email: 'zoe.martin@exemple.fr')
    assert_requested :post, CONTACTS_URL, body: hash_including(email: 'albert.durand@exemple.fr')
  end

  test 'une adresse que Brevo refuse est nommée et la tâche finit en échec' do
    stub_brevo_subscription
    stub_request(:post, CONTACTS_URL).with(body: hash_including(email: 'albert.durand@exemple.fr'))
                                     .to_return(status: 400, body: '{"code":"invalid_parameter"}')

    _, errors = capture_io do
      assert_raises(SystemExit) { @rake['newsletter:push_to_brevo'].invoke }
    end

    assert_match(/albert\.durand@exemple\.fr/, errors)
    assert_no_match(/zoe\.martin@exemple\.fr/, errors)
  end

  test 'sans clé Brevo, la tâche finit en échec sans rien pousser' do
    ENV.delete('BREVO_API_KEY')

    _, errors = capture_io do
      assert_raises(SystemExit) { @rake['newsletter:push_to_brevo'].invoke }
    end

    assert_match(/BREVO_API_KEY ou BREVO_LIST_ID manque/, errors)
    assert_not_requested :any, /api\.brevo\.com/
  end
end
