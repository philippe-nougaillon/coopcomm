# frozen_string_literal: true

require 'test_helper'

class AdministrateurNewsletterPolicyTest < ActionDispatch::IntegrationTest
  def setup
    administrateur = users(:administrateur_paris)

    newsletter = users(:bond).email
    own_newsletter = administrateur.email

    @policy = NewsletterPolicy.new(administrateur, newsletter)
    @policy_myself = NewsletterPolicy.new(administrateur, own_newsletter)
  end

  test 'accès autorisé pour un administrateur sur un abonnement à la newsletter' do
    assert @policy.new?
  end

  test 'accès interdit pour un administrateur sur un abonnement à la newsletter' do
    refute @policy.index?
    refute @policy.destroy?
    refute @policy.destroy_blocked?
  end

  test 'accès autorisé pour un administrateur sur son propre abonnement à la newsletter' do
    assert @policy_myself.destroy?
  end
end
