# frozen_string_literal: true

require 'test_helper'
require_relative '../support/faux_modele'
require_relative '../support/premium_access'

class AibboOutilConventionsTest < ActiveSupport::TestCase
  include FauxModele
  include PremiumAccess

  setup do
    brancher_faux_modele
    @manager = users(:hidalgo)
    grant_premium(@manager, users(:administrateur_paris))
  end

  teardown do
    debrancher_faux_modele
  end

  # Les conventions non validées déposées par le manager, de la plus récemment mise à jour à la plus ancienne.
  DEPOTS_DU_MANAGER = %i[analyse_en_attente analyse_en_echec analyse_de_weil analyse_hors_des_services_de_hidalgo analyse_de_patrick
                         analyse_sans_adherent analyse_deja_conventionnee analyse_citant_un_service_de_marseille
                         analyse_sur_un_service_hors_de_l_adherent].freeze

  # ==================== TESTS CRITIQUES ====================
  # Les conventions suivent la visibilité de leur liste (services du manager, organisation de l'administrateur,
  # les siennes pour l'adhérent), et leurs heures sont de l'argent conventionné. Une convention non validée n'est vue
  # que de son déposant et des administrateurs de son organisation, jamais de l'adhérent qu'elle nomme.
  test 'un manager reçoit les conventions de ses services (critique)' do
    assert_equal [['Weil Ariel', 'Informatique']], adherents_et_services(Aibbo::OutilConventions.new(@manager).call)
  end

  test 'un administrateur ne reçoit que les conventions de son organisation (critique)' do
    assert_equal [['Weil Ariel', 'Informatique'], %w[Lucas Comptabilité]],
                 adherents_et_services(Aibbo::OutilConventions.new(users(:administrateur_paris)).call)
  end

  test 'un adhérent reçoit ses propres conventions (critique)' do
    assert_equal [['Weil Ariel', 'Informatique']], adherents_et_services(Aibbo::OutilConventions.new(users(:weil)).call)
  end

  test 'un adhérent ne reçoit pas les conventions des autres adhérents (critique)' do
    resultat = Aibbo::OutilConventions.new(users(:berthout)).call

    assert_empty resultat[:conventions]
    assert_equal 0, resultat[:total]
  end

  test 'le nom d’un adhérent hors du périmètre n’est pas reconnu (critique)' do
    resultat = Aibbo::OutilConventions.new(@manager).call(adherent: 'Jackson')

    assert_match(/introuvable parmi les adhérents/, resultat[:erreur])
    assert_nil resultat[:conventions]
  end

  test 'les heures consommées et planifiées d’une convention sont celles des interventions de son adhérent et de son service (critique)' do
    Intervention.create!(adherent: users(:weil), service: services(:informatique), description: 'Dépannage fait',
                         début: Time.zone.local(2026, 3, 10, 9), workflow_state: Intervention::VALIDE).update_columns(temps_total: 4)
    Intervention.create!(adherent: users(:weil), service: services(:informatique), description: 'Dépannage prévu',
                         début_prévue: Time.zone.local(2026, 11, 10, 9), fin_prévue: Time.zone.local(2026, 11, 10, 11),
                         workflow_state: Intervention::NOUVEAU)
    Intervention.create!(adherent: users(:weil), service: services(:technique), description: 'Tonte hors convention',
                         début: Time.zone.local(2026, 3, 11, 9), workflow_state: Intervention::VALIDE).update_columns(temps_total: 9)

    resultat = travel_to(Time.zone.local(2026, 10, 26, 12)) { Aibbo::OutilConventions.new(@manager).call }
    convention = resultat[:conventions].first

    assert_equal [100.0, 4.0, 2.0, 96.0, 4], convention.values_at(:heures_conventionnées, :heures_consommées, :heures_planifiées,
                                                                  :heures_restantes, :taux_de_consommation)
    assert_equal [100.0, 4.0, 2.0], resultat.values_at(:heures_conventionnées, :heures_consommées, :heures_planifiées)
  end

  test 'une convention dont les heures consommées dépassent les heures conventionnées porte son dépassement et passe le filtre des dépassées (critique)' do
    Intervention.create!(adherent: users(:weil), service: services(:informatique), description: 'Migration des postes',
                         début: Time.zone.local(2026, 5, 4, 9), workflow_state: Intervention::VALIDE).update_columns(temps_total: 120)

    convention = travel_to(Time.zone.local(2026, 10, 26, 12)) { Aibbo::OutilConventions.new(@manager).call(depassees: true)[:conventions].sole }

    assert_equal ['Weil Ariel', 20.0, 120], convention.values_at(:adhérent, :dépassement, :taux_de_consommation)
    assert_not convention.key?(:heures_restantes)
  end

  test 'le filtre des dépassées écarte une convention restée sous ses heures conventionnées (critique)' do
    assert_empty Aibbo::OutilConventions.new(@manager).call(depassees: true)[:conventions]
  end

  test 'les heures d’une convention sans date de fin sont celles de l’année civile en cours, rendue avec elles (critique)' do
    Intervention.create!(adherent: users(:george_lucas), service: services(:comptabilite), description: 'Bilan fait l’an passé',
                         début: Time.zone.local(2025, 11, 12, 9), workflow_state: Intervention::VALIDE).update_columns(temps_total: 7)
    Intervention.create!(adherent: users(:george_lucas), service: services(:comptabilite), description: 'Bilan fait cette année',
                         début: Time.zone.local(2026, 3, 10, 9), workflow_state: Intervention::VALIDE).update_columns(temps_total: 4)

    convention = travel_to(Time.zone.local(2026, 10, 26, 12)) { Aibbo::OutilConventions.new(users(:george_lucas)).call[:conventions].sole }

    assert_equal [2026, 4.0, 196.0], convention.values_at(:année_des_heures, :heures_consommées, :heures_restantes)
  end

  test 'un adhérent ne reçoit aucune convention non validée, pas même celle qui le nomme (critique)' do
    resultat = Aibbo::OutilConventions.new(users(:weil)).call(etat: 'À valider')

    assert_match(/qu'une fois validée/, resultat[:erreur])
    assert_nil resultat[:conventions]
  end

  test 'un manager ne reçoit que les conventions non validées qu’il a déposées (critique)' do
    resultat = Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée')

    assert_equal depots_de(*DEPOTS_DU_MANAGER).sort, depots(resultat).sort
  end

  test 'un manager ne reçoit pas la convention non validée qu’un autre a déposée sur son service (critique)' do
    resultat = Aibbo::OutilConventions.new(users(:manager_paris)).call(etat: 'Non validée')

    assert_equal depots_de(:analyse_de_manager_paris), depots(resultat)
  end

  test 'un administrateur reçoit les conventions non validées déposées dans son organisation, compte désactivé compris, et aucune d’une autre (critique)' do
    resultat = Aibbo::OutilConventions.new(users(:administrateur_paris)).call(etat: 'Non validée')

    assert_equal depots_de(:analyse_d_un_compte_desactive, :analyse_de_l_administrateur_paris, :analyse_de_manager_paris, *DEPOTS_DU_MANAGER).sort,
                 depots(resultat).sort
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'un état inconnu est refusé, avec les états qui existent' do
    resultat = Aibbo::OutilConventions.new(@manager).call(etat: 'brouillon')

    assert_match(/« brouillon » n'existe pas : Validée, .*À valider, Échec et Non validée/, resultat[:erreur])
  end

  test 'l’état « Validée » rend les conventions validées, comme sans état' do
    assert_equal [['Weil Ariel', 'Informatique']], adherents_et_services(Aibbo::OutilConventions.new(@manager).call(etat: 'Validée'))
  end

  test 'sans IA configurée, les conventions non validées sont refusées, comme leur liste' do
    ENV['LLM_HOST'] = nil

    resultat = Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée')

    assert_match(/n'est pas configurée sur cette instance/, resultat[:erreur])
    assert_nil resultat[:conventions]
  end

  test 'sans IA configurée, les conventions validées restent rendues' do
    ENV['LLM_HOST'] = nil

    assert_equal [['Weil Ariel', 'Informatique']], adherents_et_services(Aibbo::OutilConventions.new(@manager).call)
  end

  test 'le filtre des dépassées est refusé pour les conventions non validées' do
    resultat = Aibbo::OutilConventions.new(@manager).call(etat: 'À valider', depassees: true)

    assert_match(/que sur une convention validée/, resultat[:erreur])
    assert_nil resultat[:conventions]
  end

  test 'le filtre par service ne garde que les conventions de ce service' do
    assert_equal [['Weil Ariel', 'Informatique']], adherents_et_services(Aibbo::OutilConventions.new(@manager).call(service: 'informatique'))
    assert_empty Aibbo::OutilConventions.new(@manager).call(service: 'Technique')[:conventions]
  end

  test 'le filtre par service ne garde que les conventions non validées de ce service' do
    assert_equal depots_de(:analyse_de_weil, :analyse_sans_adherent),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', service: 'Technique'))
  end

  test 'le service d’une convention non validée est reconnu, même quand son déposant ne le gère pas' do
    assert_equal depots_de(:analyse_hors_des_services_de_hidalgo),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', service: 'Comptabilité'))
  end

  test 'le filtre par adhérent ne garde que les conventions non validées de cet adhérent' do
    assert_equal depots_de(:analyse_de_weil, :analyse_deja_conventionnee, :analyse_sur_un_service_hors_de_l_adherent),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', adherent: 'Weil'))
  end

  test 'le filtre par adhérent retrouve une convention non validée par le nom que l’IA y a lu, quand son adhérent reste à confirmer' do
    assert_equal depots_de(:analyse_sans_adherent, :analyse_citant_un_service_de_marseille),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', adherent: 'beaumont'))
  end

  test 'le filtre par adhérent garde ensemble les conventions non validées d’un adhérent et celles où l’IA a lu son nom sans le reconnaître' do
    conventions(:analyse_citant_un_service_de_marseille).update!(analyse: { nom_adherent: 'Mairie de Weil' })

    assert_equal depots_de(:analyse_de_weil, :analyse_deja_conventionnee, :analyse_citant_un_service_de_marseille,
                           :analyse_sur_un_service_hors_de_l_adherent).sort,
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', adherent: 'Weil')).sort
  end

  test 'le nom lu par l’IA ne retrouve plus une convention non validée dont l’adhérent a été choisi depuis' do
    conventions(:analyse_de_patrick).update!(analyse: { nom_adherent: 'Beaumont' })

    assert_equal depots_de(:analyse_sans_adherent, :analyse_citant_un_service_de_marseille),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', adherent: 'beaumont'))
  end

  test 'un nom que ni un adhérent ni l’IA ne portent est refusé pour les conventions non validées' do
    resultat = Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', adherent: 'Valfictif')

    assert_match(/introuvable parmi les adhérents/, resultat[:erreur])
    assert_nil resultat[:conventions]
  end

  test 'pour les conventions non validées, la période porte sur le jour du dépôt' do
    assert_equal depots_de(:analyse_en_attente, :analyse_en_echec, :analyse_de_weil),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', du: '2026-10-05', au: '2026-10-05'))
    assert_equal depots_de(:analyse_en_attente, :analyse_en_echec, :analyse_de_weil, :analyse_hors_des_services_de_hidalgo),
                 depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée', du: '2026-10-02'))
  end

  test 'le filtre par état ne garde que les conventions non validées à cet état' do
    assert_equal depots_de(:analyse_en_echec), depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Échec'))
  end

  test 'les conventions non validées sont comptées, au total et par état' do
    resultat = Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée')

    assert_equal [DEPOTS_DU_MANAGER.size, DEPOTS_DU_MANAGER.map { |nom| conventions(nom).libelle }.tally], resultat.values_at(:total, :par_état)
  end

  test 'la convention non validée mise à jour le plus récemment vient en tête' do
    assert_equal depots_de(*DEPOTS_DU_MANAGER), depots(Aibbo::OutilConventions.new(@manager).call(etat: 'Non validée'))
  end

  test 'la période garde une convention qui la recouvre en partie, et écarte celle qui ne la touche pas' do
    assert_equal [['Weil Ariel', 'Informatique']],
                 adherents_et_services(Aibbo::OutilConventions.new(@manager).call(du: '2026-12-15', au: '2027-01-15'))
    assert_empty Aibbo::OutilConventions.new(@manager).call(du: '2027-01-01')[:conventions]
  end

  test 'la période garde une convention sans date de fin qui a commencé avant elle' do
    assert_equal [%w[Lucas Comptabilité]], adherents_et_services(Aibbo::OutilConventions.new(users(:george_lucas)).call(du: '2027-01-01'))
  end

  test 'une convention sans date de fin est rendue sans fin de période' do
    convention = Aibbo::OutilConventions.new(users(:george_lucas)).call[:conventions].sole

    assert_equal ['2025-01-01', nil], convention.values_at(:du, :au)
  end

  test 'une convention validée porte sa date de signature et son résumé' do
    conventions(:analyse_de_weil).update!(résumé: 'Le service technique est mis à la disposition de l’adhérent.')
    conventions(:analyse_de_weil).valider!

    convention = Aibbo::OutilConventions.new(@manager).call(service: 'Technique')[:conventions].sole

    assert_equal ['2024-12-16', 'Le service technique est mis à la disposition de l’adhérent.'], convention.values_at(:date_de_signature, :résumé)
  end

  test 'une convention que l’IA n’a pas fini de lire ne porte que son état, son document et son dépôt' do
    convention = Aibbo::OutilConventions.new(@manager).call(etat: 'En attente')[:conventions].sole

    assert_equal({ état: 'En attente', document: 'exemple.pdf', déposé_le: '2026-10-05 14:00', déposé_par: 'Hidalgo Anne',
                   mis_à_jour_le: '2026-10-05 14:00' }, convention)
  end

  test 'une convention en échec porte la raison de l’échec' do
    convention = Aibbo::OutilConventions.new(@manager).call(etat: 'Échec')[:conventions].sole

    assert_equal 'IA injoignable', convention[:raison_de_l_échec]
  end

  test 'une convention à valider porte ce que l’IA y a lu' do
    convention = convention_non_validee(:analyse_de_weil)

    assert_equal ['Weil Ariel', 'Technique', 350.0, '2025-01-01', '2024-12-16', 'Durée : Elle est conclue pour une durée de trois ans.'],
                 convention.values_at(:adhérent, :service, :heures_conventionnées, :du, :date_de_signature, :mémo)
    assert_not convention.key?(:adhérent_lu_à_confirmer)
  end

  test 'une convention à valider porte sa date de fin et son résumé quand l’IA les a lus' do
    assert_equal '2024-12-31', convention_non_validee(:analyse_hors_des_services_de_hidalgo)[:au]
    assert_equal 'La Communauté de Communes met ses services technique et informatique à la disposition de la commune de Beaumont.',
                 convention_non_validee(:analyse_sans_adherent)[:résumé]
  end

  test 'une convention à valider sans adhérent reconnu porte le nom lu par l’IA, à confirmer' do
    convention = convention_non_validee(:analyse_sans_adherent)

    assert_equal [nil, 'Beaumont'], convention.values_at(:adhérent, :adhérent_lu_à_confirmer)
  end

  test 'une convention à valider dont l’IA n’a pas lu les heures n’en porte aucune' do
    assert_not convention_non_validee(:analyse_citant_un_service_de_marseille).key?(:heures_conventionnées)
  end

  test 'une convention à valider porte les mots du document sur lesquels chaque valeur se base' do
    assert_equal({ adhérent: 'ET la commune de Beaumont', service_et_heures: 'Service technique 350 heures',
                   date_de_signature: 'Fait à Valfictif, le 16 décembre 2024' }, convention_non_validee(:analyse_sans_adherent)[:basé_sur])
  end

  test 'un extrait introuvable dans le texte du document est signalé, et lui seul' do
    assert_equal [:date_de_signature], convention_non_validee(:analyse_de_weil)[:extraits_introuvables]
    assert_not convention_non_validee(:analyse_sans_adherent).key?(:extraits_introuvables)
  end

  test 'une date de début reprise de la date de signature est annoncée comme déduite' do
    assert_equal 'début repris de la date de signature', convention_non_validee(:analyse_sans_adherent)[:déduit]
    assert_not convention_non_validee(:analyse_de_weil).key?(:déduit)
  end

  test 'ce qui empêche de valider une convention est rendu, et rien quand elle peut l’être' do
    assert_equal 'Adhérent doit être rempli(e)', convention_non_validee(:analyse_sans_adherent)[:empêche_la_validation]
    assert_equal 'Cet adhérent a déjà une convention pour ce service dans cette période.',
                 convention_non_validee(:analyse_deja_conventionnee)[:empêche_la_validation]
    assert_not convention_non_validee(:analyse_de_weil).key?(:empêche_la_validation)
  end

  test 'un manager apprend que seul un administrateur valide la convention d’un service qu’il ne gère pas' do
    assert_match(/Seul un administrateur peut valider/, convention_non_validee(:analyse_hors_des_services_de_hidalgo)[:empêche_la_validation])
  end

  test 'pour un administrateur, rien n’empêche de valider la convention d’un service que son déposant ne gère pas' do
    resultat = Aibbo::OutilConventions.new(users(:administrateur_paris)).call(etat: 'À valider')

    assert_not resultat[:conventions].find { |convention| depots_de(:analyse_hors_des_services_de_hidalgo).include?(convention[:déposé_le]) }
                                     .key?(:empêche_la_validation)
  end

  private

  # Adhérent et service de chaque convention rendue, dans l'ordre du résultat.
  def adherents_et_services(resultat)
    resultat[:conventions].map { |convention| convention.values_at(:adhérent, :service) }
  end

  # Jour et heure de dépôt de chaque convention non validée rendue, dans l'ordre du résultat : c'est ce qui les distingue,
  # les analyses des fixtures portent toutes le même document.
  def depots(resultat)
    resultat[:conventions].map { |convention| convention[:déposé_le] }
  end

  # Jour et heure de dépôt des conventions nommées, tels que l'outil les rend.
  def depots_de(*noms)
    noms.map { |nom| conventions(nom).created_at.strftime('%Y-%m-%d %H:%M') }
  end

  # La convention nommée, telle que l'outil la rend au manager parmi ses conventions à valider.
  def convention_non_validee(nom)
    Aibbo::OutilConventions.new(@manager).call(etat: 'À valider')[:conventions].find { |convention| depots_de(nom).include?(convention[:déposé_le]) }
  end
end
