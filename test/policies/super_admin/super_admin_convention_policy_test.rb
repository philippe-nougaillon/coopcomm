# frozen_string_literal: true

require 'test_helper'

class SuperAdminConventionPolicyTest < ActionDispatch::IntegrationTest
  def setup
    super_admin = users(:philippe_super_admin)

    @super_admin_initial = ENV.fetch('SUPER_ADMIN', nil)
    ENV['SUPER_ADMIN'] = super_admin.email

    @policy = ConventionPolicy.new(super_admin, conventions(:convention_sans_fin))
    @policy_analyse = ConventionPolicy.new(super_admin, conventions(:analyse_de_weil))
    @policy_analyse_autre_org = ConventionPolicy.new(super_admin, conventions(:analyse_de_marseille))
  end

  def teardown
    ENV['SUPER_ADMIN'] = @super_admin_initial
    ENV.delete('SUPER_ADMIN') if @super_admin_initial.nil?
  end

  # ==================== TESTS CRITIQUES ====================
  # L'analyse par l'IA est réservée au super-administrateur, qui reste borné à son organisation.
  test 'accès autorisé pour un super admin sur une convention de son organisation (critique)' do
    assert @policy.analyser?
    assert @policy.analyses?
  end

  test 'accès autorisé pour un super admin sur une analyse déposée dans son organisation (critique)' do
    assert @policy_analyse.show?
    assert @policy_analyse.edit?
    assert @policy_analyse.update?
    assert @policy_analyse.destroy?
    assert @policy_analyse.relancer?
    assert @policy_analyse.valider?
  end

  test 'accès interdit pour un super admin sur une analyse déposée dans une autre organisation (critique)' do
    refute @policy_analyse_autre_org.show?
    refute @policy_analyse_autre_org.edit?
    refute @policy_analyse_autre_org.update?
    refute @policy_analyse_autre_org.destroy?
    refute @policy_analyse_autre_org.relancer?
    refute @policy_analyse_autre_org.valider?
  end

  # ==================== /TESTS CRITIQUES ====================
end
