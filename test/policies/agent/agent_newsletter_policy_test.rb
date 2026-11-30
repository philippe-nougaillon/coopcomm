# frozen_string_literal: true

require 'test_helper'

class AgentNewsletterPolicyTest < ActionDispatch::IntegrationTest
  def setup
    agent = users(:martin_technique_paris)

    newsletter = newsletters(:bond)
    own_newsletter = newsletters(:martin_account)

    @policy = NewsletterPolicy.new(agent, newsletter)
    @policy_myself = NewsletterPolicy.new(agent, own_newsletter)
  end

  test 'accès autorisé pour un agent sur un abonnement à la newsletter' do
    assert @policy.new?
  end

  test 'accès interdit pour un agent sur un abonnement à la newsletter' do
    refute @policy.index?
    refute @policy.destroy?
  end

  test 'accès autorisé pour un agent sur son propre abonnement à la newsletter' do
    assert @policy_myself.destroy?
  end
end
