# frozen_string_literal: true

require 'test_helper'

class AdherentNewsletterPolicyTest < ActionDispatch::IntegrationTest
  def setup
    adherent = users(:weil)

    newsletter = users(:bond).email
    own_newsletter = adherent.email

    @policy = NewsletterPolicy.new(adherent, newsletter)
    @policy_myself = NewsletterPolicy.new(adherent, own_newsletter)
  end

  test 'accès autorisé pour un adhérent sur un abonnement à la newsletter' do
    assert @policy.new?
  end

  test 'accès interdit pour un adhérent sur un abonnement à la newsletter' do
    refute @policy.index?
    refute @policy.destroy?
    refute @policy.destroy_blocked?
  end

  test 'accès autorisé pour un adhérent sur son propre abonnement à la newsletter' do
    assert @policy_myself.destroy?
  end
end
