# frozen_string_literal: true

require 'test_helper'

class SuperAdminMessageriePolicyTest < ActionDispatch::IntegrationTest
  def setup
    super_admin = users(:philippe_super_admin)

    @super_admin_initial = ENV.fetch('SUPER_ADMIN', nil)
    ENV['SUPER_ADMIN'] = super_admin.email

    @policy_aibbo = MessageriePolicy.new(super_admin, users(:AIBBO))
  end

  def teardown
    ENV['SUPER_ADMIN'] = @super_admin_initial
    ENV.delete('SUPER_ADMIN') if @super_admin_initial.nil?
  end

  test 'accès autorisé pour un super admin sur une conversation avec AÏBBO (critique)' do
    assert @policy_aibbo.aibbo?
  end
end
