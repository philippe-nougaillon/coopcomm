# frozen_string_literal: true

require 'test_helper'

class ManagerNewsletterPolicyTest < ActionDispatch::IntegrationTest
  def setup
    manager = users(:hidalgo)

    newsletter = users(:bond).email
    own_newsletter = manager.email

    @policy = NewsletterPolicy.new(manager, newsletter)
    @policy_myself = NewsletterPolicy.new(manager, own_newsletter)
  end

  test 'accès autorisé pour un manager sur un abonnement à la newsletter' do
    assert @policy.new?
  end

  test 'accès interdit pour un manager sur un abonnement à la newsletter' do
    refute @policy.index?
    refute @policy.destroy?
    refute @policy.destroy_blocked?
  end

  test 'accès autorisé pour un manager sur son propre abonnement à la newsletter' do
    assert @policy_myself.destroy?
  end
end
