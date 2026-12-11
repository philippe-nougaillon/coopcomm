# frozen_string_literal: true

module Aibbo
  # Ce qu'AÏBBO lit des conventions : les deux listes que l'utilisateur ouvre déjà, les validées avec leurs heures et celles que l'IA lit encore.
  class OutilConventions < Outil
    include ConventionsHelper

    LIGNES = 30
    ETATS = Convention.workflow_spec.states.values.to_h { |etat| [etat.meta[:libelle], etat.name.to_s] }.merge('Non validée' => nil).freeze

    description "Donne les conventions que l'utilisateur voit dans CoopComm. Une convention fixe, pour un adhérent et un service, " \
                "un nombre d'heures conventionnées par année civile. Par convention : sa référence, l'adhérent, le service, la période " \
                "(sans « au » quand elle n'a pas de date de fin), l'année des heures, qui est l'année civile en cours comme sur la liste des conventions, " \
                "les heures conventionnées, les heures consommées (temps de travail des interventions commencées dans l'année), " \
                "les heures planifiées (interventions prévues dans l'année et pas encore commencées), les heures restantes ou le dépassement, " \
                'le taux de consommation, la date de signature, le résumé, le nom du document et le mémo, avec les totaux des conventions retenues. ' \
                'Tous les filtres sont facultatifs et se cumulent ; la période garde les conventions qui la recouvrent, même en partie. ' \
                "Les #{LIGNES} conventions les plus récentes sont listées. " \
                "Sans etat, seules les conventions validées sont rendues. Avec etat « Non validée » : toutes les conventions déposées pour être " \
                "lues par l'IA et pas encore validées, que seuls leur déposant et les administrateurs voient — c'est l'etat à donner dès qu'on " \
                'demande les conventions déposées, importées, en cours ou à vérifier sans nommer une étape ; les autres valeurs ne gardent ' \
                "qu'une étape. Elles sont rendues de la plus récemment mise à jour à la plus ancienne, avec leur nombre par état. " \
                'Par convention non validée : son état, le nom du document, le dépôt (jour, heure et personne), la dernière mise à jour ' \
                "et, pour un échec, sa raison ; pour une convention à valider ou en échec, ce que l'IA y a lu (adhérent, ou le nom lu quand " \
                "aucun adhérent n'a été reconnu, service, heures conventionnées, période, date de signature, résumé), le mémo, les mots du " \
                'document sur lesquels chaque valeur se base, ceux de ces extraits qui sont introuvables dans le texte, ce qui a été déduit, ' \
                "et ce qui empêche encore de la valider, qui n'est pas la raison de l'échec. Pour elles, la période porte sur le jour du dépôt : " \
                "n'en donne une que si la question en nomme une. Une clé « erreur » dit ce qu'il faut demander à l'utilisateur."

    parameters do
      string :du, required: false, description: 'Premier jour de la période, au format AAAA-MM-JJ'
      string :au, required: false, description: 'Dernier jour de la période, inclus, au format AAAA-MM-JJ'
      string :service, required: false, description: 'Nom du service, par exemple Technique'
      string :adherent, required: false,
                        description: "Nom de l'adhérent : la commune ou la structure signataire de la convention ; pour une convention non validée, " \
                                     "aussi le nom que l'IA y a lu"
      boolean :depassees, required: false,
                          description: 'Pour ne garder que les conventions dont les heures consommées dépassent les heures conventionnées'
      string :etat, required: false, enum: ETATS.keys,
                    description: 'Sans lui, « Validée ». « Non validée » : toutes celles qui ne le sont pas encore, quelle que soit leur étape. ' \
                                 "Une étape seule : « En attente », « En attente de l'IA » et « Analyse en cours » (pas encore lue), " \
                                 "« À valider » (lue par l'IA, à relire), « Échec » (lecture en échec, la raison est rendue)"
    end

    def name
      'conventions'
    end

    def execute(du: nil, au: nil, service: nil, adherent: nil, depassees: nil, etat: nil)
      raise Refus, "L'état « #{etat} » n'existe pas : #{ETATS.keys.to_sentence}." if etat.present? && ETATS.exclude?(etat)

      non_validees = etat.present? && ETATS[etat] != Convention::VALIDE
      if non_validees
        raise Refus, "Un adhérent ne voit une convention qu'une fois validée." if @utilisateur.adhérent?
        raise Refus, "L'analyse par l'IA n'est pas configurée sur cette instance." unless InterrogerIa.configuree?
        raise Refus, 'Les heures consommées ne se comptent que sur une convention validée.' if depassees
      end
      visibles = Convention.visible_to(@utilisateur)
      conventions = non_validees ? visibles.without_validé_state : visibles.with_validé_state
      if service.present?
        services = Service.where(id: conventions.select(:service_id)).or(Service.where(id: @utilisateur.get_services_by_role.select(:id)))
        conventions = conventions.where(service: designe(services, service, 'service'))
      end
      if adherent.present?
        adherents = User.where(id: conventions.select(:user_id)).or(User.visible_to(@utilisateur).adhérent)
        lues = conventions.where(user_id: nil).where("unaccent(conventions.analyse ->> 'nom_adherent') ILIKE unaccent(?)",
                                                     "%#{Convention.sanitize_sql_like(adherent.strip)}%")
        connu = designe(adherents, adherent, 'adhérent') unless lues.exists? && adherents.search_with_generic_name(adherent).none?
        conventions = conventions.where(user_id: Array(connu&.id)).or(lues)
      end
      if non_validees
        debut = jour(du)&.beginning_of_day
        fin = jour(au)&.end_of_day
        conventions = conventions.where(created_at: debut..fin) if debut || fin
        conventions = conventions.where(workflow_state: ETATS[etat]) if ETATS[etat]
        par_etat = conventions.group(:workflow_state).count
        recentes = conventions.includes(:user, :service, :deposant, document_attachment: :blob).order(updated_at: :desc).limit(LIGNES)
        return { total: par_etat.values.sum, liste_complète: par_etat.values.sum <= LIGNES,
                 par_état: par_etat.transform_keys { |nom| ETATS.key(nom) },
                 conventions: recentes.map { |convention| ligne_non_validee(convention) } }
      end
      conventions = conventions.where(date_fin_prévue: [nil, jour(du).to_date..]) if du.present?
      conventions = conventions.where(date_début: ..jour(au).to_date) if au.present?

      mesurees = ConventionsDeLAnnee.avec_heures(conventions.ordered, Date.current.all_year).preload(document_attachment: :blob)
      mesurees = mesurees.having('COALESCE(SUM(interventions.temps_total), 0) > conventions.heures_conventionnees') if depassees
      retenues = mesurees.to_a
      { total: retenues.size, liste_complète: retenues.size <= LIGNES,
        heures_conventionnées: retenues.sum { |convention| convention.heures_conventionnees.to_f }.round(1),
        heures_consommées: retenues.sum { |convention| convention.consommees.to_f }.round(1),
        heures_planifiées: retenues.sum { |convention| convention.prevues.to_f }.round(1),
        conventions: retenues.first(LIGNES).map { |convention| ligne(convention) } }
    end

    private

    def ligne(convention)
      conventionnees = convention.heures_conventionnees.to_f
      consommees = convention.consommees.to_f.round(1)
      restantes = (conventionnees - consommees).round(1)
      { réf: convention.ref, adhérent: convention.user.nom_prénom.strip, service: convention.service.nom,
        du: convention.date_début.to_s, au: convention.date_fin_prévue&.to_s, année_des_heures: Date.current.year,
        heures_conventionnées: conventionnees, heures_consommées: consommees, heures_planifiées: convention.prevues.to_f.round(1),
        heures_restantes: (restantes unless restantes.negative?), dépassement: (-restantes if restantes.negative?),
        taux_de_consommation: conventionnees.positive? ? ((consommees / conventionnees) * 100).round : 0,
        date_de_signature: convention.date_signature&.to_s, résumé: convention.résumé.presence,
        document: (convention.document.filename.to_s if convention.document.attached?), mémo: convention.mémo.presence }.compact
    end

    # La ligne de la liste des analyses, puis, quand la fiche les montre (convention à valider ou en échec), les champs de la fiche.
    def ligne_non_validee(convention)
      lu = convention.analyse || {}
      ligne = { état: convention.libelle, document: (convention.document.filename.to_s if convention.document.attached?),
                déposé_le: horodatage(convention.created_at), déposé_par: convention.deposant&.nom_prénom&.strip,
                mis_à_jour_le: horodatage(convention.updated_at), raison_de_l_échec: (lu['erreur'] if convention.échec?) }
      return ligne.compact unless convention.can_valider?

      heures = convention.heures_conventionnees.to_f
      extraits = { adhérent: lu['adherent'], service_et_heures: lu['service'], début: lu['date_debut'], fin: lu['date_fin'],
                   date_de_signature: lu['date_signature'] }.select { |_, extrait| extrait&.dig('extrait').present? }
      blocage = convention.erreurs_de_validation.full_messages.to_sentence.presence
      unless blocage || ConventionPolicy.new(@utilisateur, convention).valider?
        blocage = "Seul un administrateur peut valider une convention d'un service que vous ne gérez pas."
      end
      ligne.merge(adhérent: convention.user&.nom_prénom&.strip, adhérent_lu_à_confirmer: (lu['nom_adherent'] unless convention.user),
                  service: convention.service&.nom, heures_conventionnées: (heures if heures.positive?),
                  du: convention.date_début&.to_s, au: convention.date_fin_prévue&.to_s, date_de_signature: convention.date_signature&.to_s,
                  résumé: convention.résumé.presence, mémo: convention.mémo.presence,
                  basé_sur: extraits.transform_values { |extrait| extrait['extrait'].squish }.presence,
                  extraits_introuvables: extraits.select { |_, extrait| extrait['retrouve'] == false }.keys.presence,
                  déduit: debut_deduit(convention), empêche_la_validation: blocage).compact
    end
  end
end
