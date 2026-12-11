# frozen_string_literal: true

require 'test_helper'

class AdministrateurConventionPolicyTest < ActionDispatch::IntegrationTest
  def setup
    @administrateur = users(:administrateur_paris)

    convention = conventions(:convention_paris)
    convention_autre_org = conventions(:convention_marseille)

    @policy = ConventionPolicy.new(@administrateur, convention)
    @policy_analyse = ConventionPolicy.new(@administrateur, conventions(:analyse_de_weil))
    @policy_autre_org = ConventionPolicy.new(@administrateur, convention_autre_org)
    @policy_analyse_autre_org = ConventionPolicy.new(@administrateur, conventions(:analyse_de_marseille))
  end

  test 'accès autorisé pour un administrateur sur une convention de son organisation' do
    assert @policy.index?
    assert @policy.new?
    assert @policy.create?
    assert @policy.services_for_adherent?
    assert @policy.show?
    assert @policy.destroy?
    assert @policy.edit?
    assert @policy.update?
    assert @policy.pdf?
  end

  # ==================== TESTS CRITIQUES ====================
  # L'analyse par l'IA coûte à chaque document : elle est réservée au super-administrateur.
  test 'accès interdit pour un administrateur sur une convention de son organisation (critique)' do
    refute @policy.analyser?
    refute @policy.analyses?
  end

  test 'accès interdit pour un administrateur sur une analyse déposée dans son organisation (critique)' do
    refute @policy_analyse.show?
    refute @policy_analyse.edit?
    refute @policy_analyse.update?
    refute @policy_analyse.destroy?
    refute @policy_analyse.pdf?
    refute @policy_analyse.relancer?
    refute @policy_analyse.valider?
  end

  # ==================== /TESTS CRITIQUES ====================

  test "accès interdit pour un administrateur sur une convention d'une autre organisation" do
    refute @policy_autre_org.show?
    refute @policy_autre_org.edit?
    refute @policy_autre_org.update?
    refute @policy_autre_org.destroy?
  end

  test 'accès interdit pour un administrateur sur une analyse déposée dans une autre organisation' do
    refute @policy_analyse_autre_org.show?
    refute @policy_analyse_autre_org.edit?
    refute @policy_analyse_autre_org.update?
    refute @policy_analyse_autre_org.destroy?
    refute @policy_analyse_autre_org.relancer?
    refute @policy_analyse_autre_org.valider?
  end

  test 'scope : un administrateur ne voit que les conventions de son organisation' do
    scope = ConventionPolicy::Scope.new(@administrateur, Convention.all).resolve

    assert_includes scope, conventions(:convention_paris)
    refute_includes scope, conventions(:convention_marseille)
  end
end
