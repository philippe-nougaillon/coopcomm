# frozen_string_literal: true

require 'test_helper'

class ManagerConventionPolicyTest < ActionDispatch::IntegrationTest
  def setup
    @manager = users(:hidalgo)

    convention = conventions(:convention_paris)
    convention_autre_org = conventions(:convention_marseille)

    @policy = ConventionPolicy.new(@manager, convention)
    @policy_analyse = ConventionPolicy.new(@manager, conventions(:analyse_de_weil))
    @policy_analyse_hors_de_ses_services = ConventionPolicy.new(@manager, conventions(:analyse_hors_des_services_de_hidalgo))
    @policy_autre_service = ConventionPolicy.new(users(:manager_paris), convention)
    @policy_analyse_d_un_autre = ConventionPolicy.new(users(:manager_paris), conventions(:analyse_de_patrick))
    @policy_autre_org = ConventionPolicy.new(@manager, convention_autre_org)
  end

  test 'accès autorisé pour un manager sur une convention de son service' do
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
  test 'accès interdit pour un manager sur une convention de son service (critique)' do
    refute @policy.analyser?
    refute @policy.analyses?
  end

  test 'accès interdit pour un manager sur une analyse qu’il a déposée (critique)' do
    refute @policy_analyse.show?
    refute @policy_analyse.edit?
    refute @policy_analyse.update?
    refute @policy_analyse.destroy?
    refute @policy_analyse.pdf?
    refute @policy_analyse.relancer?
    refute @policy_analyse.valider?
  end

  test 'accès interdit pour un manager sur une analyse qu’il a déposée sur un service qu’il ne gère pas (critique)' do
    refute @policy_analyse_hors_de_ses_services.show?
    refute @policy_analyse_hors_de_ses_services.edit?
    refute @policy_analyse_hors_de_ses_services.update?
    refute @policy_analyse_hors_de_ses_services.destroy?
    refute @policy_analyse_hors_de_ses_services.relancer?
    refute @policy_analyse_hors_de_ses_services.valider?
  end

  # ==================== /TESTS CRITIQUES ====================

  test "accès interdit pour un manager sur une convention d'un service qu'il ne gère pas" do
    refute @policy_autre_service.show?
    refute @policy_autre_service.edit?
    refute @policy_autre_service.update?
    refute @policy_autre_service.destroy?
  end

  test 'accès interdit pour un manager sur une analyse déposée par un autre sur un service qu’il gère' do
    refute @policy_analyse_d_un_autre.show?
    refute @policy_analyse_d_un_autre.edit?
    refute @policy_analyse_d_un_autre.update?
    refute @policy_analyse_d_un_autre.destroy?
    refute @policy_analyse_d_un_autre.relancer?
    refute @policy_analyse_d_un_autre.valider?
  end

  test "accès interdit pour un manager sur une convention d'une autre organisation" do
    refute @policy_autre_org.show?
    refute @policy_autre_org.edit?
    refute @policy_autre_org.update?
    refute @policy_autre_org.destroy?
  end

  test "scope : un manager ne voit que les conventions des services qu'il gère" do
    scope = ConventionPolicy::Scope.new(@manager, Convention.all).resolve

    assert_includes scope, conventions(:convention_paris)
    refute_includes scope, conventions(:convention_marseille)
  end
end
