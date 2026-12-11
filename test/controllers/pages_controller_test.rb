# frozen_string_literal: true

require 'test_helper'
require_relative '../support/compte_aibbo'

class PagesControllerTest < ActionDispatch::IntegrationTest
  include CompteAibbo

  # La seule adresse que WebMock laisse répondre : toute autre requête vers Mistral fait tomber le test.
  ADRESSE_DU_MODELE = 'https://api.eu.mistral.ai/v1/chat/completions'

  setup do
    @clé_mistral_initiale = ENV.fetch('MISTRAL_AI_API_KEY', nil)
    ENV['MISTRAL_AI_API_KEY'] = 'clé-de-test'
    @super_admin_initial = ENV.fetch('SUPER_ADMIN', nil)
    ENV['SUPER_ADMIN'] = users(:philippe_super_admin).email
  end

  teardown do
    ENV['MISTRAL_AI_API_KEY'] = @clé_mistral_initiale
    ENV['SUPER_ADMIN'] = @super_admin_initial
    ENV.delete('SUPER_ADMIN') if @super_admin_initial.nil?
  end

  test 'l’assistant n’affiche aucune proposition sans soumission' do
    sign_in users(:philippe_super_admin)

    get assistant_url

    assert_response :success
    assert_nil assigns(:results)
  end

  test 'l’assistant ne sollicite pas le LLM sans clic sur le bouton de génération' do
    sign_in users(:philippe_super_admin)

    get assistant_url

    assert_response :success
    assert_not_requested :post, ADRESSE_DU_MODELE
    assert_nil assigns(:results)
  end

  test 'l’assistant signale le manque d’interventions sans solliciter le LLM' do
    sign_in users(:philippe_super_admin)

    get assistant_url, params: { commit: 'Lancer la génération de propositions' }

    assert_response :success
    assert_not_requested :post, ADRESSE_DU_MODELE
    assert_match(/pas encore assez/, assigns(:results))
  end

  test 'l’assistant refuse de générer en dessous du minimum d’interventions' do
    sign_in users(:philippe_super_admin)

    get assistant_url(commit: 'Générer')

    assert_response :success
    assert_match(/pas encore assez d'interventions/i, assigns(:results))
  end

  test 'l’assistant n’envoie les intitulés des interventions qu’au point d’accès européen de Mistral (critique)' do
    sign_in users(:philippe_super_admin)
    cree_interventions_planifiees(10)
    stub_request(:post, ADRESSE_DU_MODELE)
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: file_fixture('responseMistralReponse.json').read)

    get assistant_url(commit: 'Générer')

    assert_requested(:post, ADRESSE_DU_MODELE, times: 1) { |requete| requete.body.include?('Intervention planifiée 0') }
  end

  test 'la proposition du LLM est affichée mise en forme' do
    sign_in users(:philippe_super_admin)
    cree_interventions_planifiees(10)
    stub_request(:post, ADRESSE_DU_MODELE)
      .to_return(status: 200,
                 headers: { 'Content-Type' => 'application/json' },
                 body: {
                   id: 'cmpl-test', object: 'chat.completion', created: 1, model: 'mistral-large-latest',
                   choices: [{ index: 0, message: { role: 'assistant', content: '**Tailler les haies**' },
                               finish_reason: 'stop' }],
                   usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 }
                 }.to_json)

    get assistant_url(commit: 'Générer')

    assert_response :success
    assert_match(/Tailler les haies/, assigns(:results))
    assert_match(%r{<strong>}, assigns(:results))
    assert_nil assigns(:is_failed)
  end

  test 'un échec du LLM est signalé sans planter' do
    sign_in users(:philippe_super_admin)
    cree_interventions_planifiees(10)
    stub_request(:post, ADRESSE_DU_MODELE).to_return(status: 500, body: 'boom')

    get assistant_url(commit: 'Générer')

    assert_response :success
    assert assigns(:is_failed)
    assert_match(/Veuillez attendre/i, assigns(:results))
  end

  test 'une image écrite par le LLM dans sa proposition n’est pas affichée (critique)' do
    sign_in users(:philippe_super_admin)
    cree_interventions_planifiees(10)
    stub_request(:post, ADRESSE_DU_MODELE)
      .to_return(status: 200,
                 headers: { 'Content-Type' => 'application/json' },
                 body: {
                   id: 'cmpl-test', object: 'chat.completion', created: 1, model: 'mistral-large-latest',
                   choices: [{ index: 0, message: { role: 'assistant', content: 'Tailler ![x](https://exemple.test/?q=secret)' },
                               finish_reason: 'stop' }],
                   usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 }
                 }.to_json)

    get assistant_url(commit: 'Générer')

    assert_dom 'p', text: /Tailler/
    assert_dom 'img[src*="exemple.test"]', count: 0
  end

  test 'l’assistant annonce le modèle qui a répondu' do
    sign_in users(:philippe_super_admin)
    cree_interventions_planifiees(10)
    modele_interroge = nil
    stub_request(:post, ADRESSE_DU_MODELE)
      .with { |requete| modele_interroge = JSON.parse(requete.body)['model'] }
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: file_fixture('responseMistralReponse.json').read)

    get assistant_url(commit: 'Générer')

    assert_not_nil modele_interroge
    assert_dom 'span', text: "(#{modele_interroge})"
  end

  test 'les mentions légales sont affichées sans être connecté' do
    get mentions_legales_url

    assert_response :success
  end

  test 'la page de bienvenue est affichée avec succès' do
    get welcome_url
    assert_response :success
  end

  test 'la page de bienvenue est affichée sans être connecté' do
    get welcome_url

    assert_response :success
  end

  test 'la page de bienvenue est affichée en étant connecté' do
    sign_in users(:hidalgo)

    get welcome_url
    assert_response :success
  end

  test 'la page de bienvenue utilise son layout dédié' do
    get welcome_url

    assert_template layout: 'layouts/welcome'
  end

  test 'la page de bienvenue propose de s’inscrire à la newsletter même quand Brevo n’est pas réglé' do
    get welcome_url

    assert_not_predicate BrevoNewsletter, :configured?
    assert_dom 'form#nouvelle_newsletter input[type=email]'
  end

  test 'les pages solution, tarifs et contact sont affichées sans être connecté' do
    %i[solution_url tarifs_url contact_url].each do |route|
      get send(route)

      assert_response :success, "#{route} doit être publique"
    end
  end

  test 'la page d’accueil est affichée pour un utilisateur connecté' do
    sign_in users(:hidalgo)

    get home_url

    assert_response :success
  end

  # doit être proposé nulle part.
  test 'l’action rapide « nouvel utilisateur » de la page d’accueil mène au formulaire de création d’un utilisateur' do
    sign_in users(:hidalgo)

    get home_url

    assert_select "a[href=?]", admin_create_new_user_path
  end

  test 'un agent n’a aucune action rapide de gestion sur la page d’accueil' do
    sign_in users(:bond)

    get home_url

    assert_select "a[href=?]", admin_create_new_user_path, count: 0
  end

  test 'la page d’accueil affiche avant 7h la bannière du créneau 20h' do
    sign_in users(:hidalgo)

    travel_to Time.new(2026, 7, 1, 3, 0, 0) do
      get home_url
    end

    assert_equal ApplicationController::BACKGROUND_COLORS[20], assigns(:banner_background_color)
    assert_equal 'banner/banner_20h.jpg', assigns(:banner_image_name)
  end

  test 'la page d’accueil affiche à 7h la bannière du créneau plancher 8h' do
    sign_in users(:hidalgo)

    travel_to Time.new(2026, 7, 1, 7, 0, 0) do
      get home_url
    end

    assert_equal ApplicationController::BACKGROUND_COLORS[8], assigns(:banner_background_color)
  end

  test 'la page d’accueil affiche à 19h la bannière du créneau plafond 18h' do
    sign_in users(:hidalgo)

    travel_to Time.new(2026, 7, 1, 19, 0, 0) do
      get home_url
    end

    assert_equal ApplicationController::BACKGROUND_COLORS[18], assigns(:banner_background_color)
  end

  test 'la page d’accueil affiche à midi la bannière du créneau 12h' do
    sign_in users(:hidalgo)

    travel_to Time.new(2026, 7, 1, 12, 0, 0) do
      get home_url
    end

    assert_equal ApplicationController::BACKGROUND_COLORS[12], assigns(:banner_background_color)
  end

  # les fixtures partagent toutes le même updated_at : d'où le décalage explicite.
  test 'le bouton Terminer d’une fille de pointage mène au pointage de son modèle' do
    mère  = interventions(:intervention_repete)
    fille = interventions(:intervention_fille)
    fille.update_columns(template_slug: mère.slug, updated_at: 1.minute.from_now)
    sign_in users(:martin_technique_paris)

    get home_url

    assert_response :success
    assert_select "form[action=?][method=?]", pointer_intervention_path(mère), 'get'
    assert_select "form[action=?]", terminer_intervention_path(fille), count: 0
  end

  test 'le bouton Terminer d’une intervention hors pointage déclenche directement sa terminaison' do
    intervention = interventions(:nouvelle_intervention)
    intervention.update_columns(updated_at: 1.minute.from_now, temps_de_pause: 0)
    sign_in users(:martin_technique_paris)

    get home_url

    assert_response :success
    assert_nil intervention.template_slug
    assert_select "form[action=?][method=?]", terminer_intervention_path(intervention), 'post'
  end

  # de son action.
  test 'le bouton Terminer d’une intervention sans date de fin renvoie au formulaire de modification' do
    intervention = interventions(:nouvelle_intervention)
    intervention.update_columns(fin: nil, updated_at: 1.minute.from_now)
    sign_in users(:martin_technique_paris)

    get home_url

    assert_response :success
    assert_select "form[action=?][method=?]", edit_intervention_path(intervention), 'get' do
      assert_select "input[type=hidden][name=terminer][value=?]", '1'
    end
    assert_select "form[action=?]", terminer_intervention_path(intervention), count: 0
  end

  # ==================== TESTS CRITIQUES ====================
  # Les conventions de la page d'accueil suivent la visibilité de leur liste : les services du manager,
  # l'organisation de l'administrateur, les siennes pour l'adhérent — jamais celles d'une autre organisation.
  test 'la page d’accueil d’un manager porte les conventions de l’année de ses services, avec leurs heures (critique)' do
    sign_in users(:hidalgo)

    travel_to Time.zone.local(2026, 10, 26, 12) do
      get home_url
    end

    assert_equal [{ service: 'Informatique', adherent: 'Weil Ariel', du: '2026-01-01', au: '2026-12-31',
                    conventionnees: 100.0, consommees: 0.0, prevues: 0.0 }], assigns(:conventions)
  end

  test 'la page d’accueil d’un administrateur porte les conventions de l’année de sa seule organisation (critique)' do
    sign_in users(:administrateur_paris)

    travel_to Time.zone.local(2026, 10, 26, 12) do
      get home_url
    end

    assert_equal %w[Comptabilité Informatique], assigns(:conventions).map { |convention| convention[:service] }.sort
  end

  test 'la page d’accueil d’un adhérent porte ses conventions de l’année (critique)' do
    sign_in users(:weil)

    travel_to Time.zone.local(2026, 10, 26, 12) do
      get home_url
    end

    assert_equal ['Weil Ariel'], assigns(:conventions).map { |convention| convention[:adherent] }
  end

  test 'la page d’accueil d’un adhérent ne porte pas les conventions des autres adhérents (critique)' do
    sign_in users(:berthout)

    travel_to Time.zone.local(2026, 10, 26, 12) do
      get home_url
    end

    assert_empty assigns(:conventions)
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'la page d’accueil d’un agent ne porte aucune convention' do
    sign_in users(:bond)

    get home_url

    assert_nil assigns(:conventions)
  end

  test 'une convention d’une autre année n’est pas sur la page d’accueil' do
    sign_in users(:hidalgo)

    travel_to Time.zone.local(2027, 3, 1, 12) do
      get home_url
    end

    assert_empty assigns(:conventions)
  end

  test 'les heures planifiées d’une convention de la page d’accueil sont la durée prévue des interventions pas encore commencées, par agent affecté' do
    Intervention.create!(adherent: users(:weil), service: services(:informatique), description: 'Audit planifié',
                         workflow_state: Intervention::NOUVEAU, agents: [users(:hidalgo), users(:administrateur_paris)],
                         début_prévue: Time.zone.local(2026, 5, 10, 9), fin_prévue: Time.zone.local(2026, 5, 10, 11))
    sign_in users(:hidalgo)

    travel_to Time.zone.local(2026, 10, 26, 12) do
      get home_url
    end

    assert_equal 4.0, assigns(:conventions).first[:prevues]
  end

  test 'les heures planifiées d’une convention de la page d’accueil ignorent les interventions commencées et les modèles de pointage' do
    Intervention.create!(adherent: users(:weil), service: services(:informatique), description: 'Maintenance du serveur',
                         workflow_state: Intervention::VALIDE, début: Time.zone.local(2026, 2, 10, 9)).update_columns(temps_total: 6)
    Intervention.create!(adherent: users(:weil), service: services(:informatique), description: 'Pointage du site', repeter: true,
                         début_prévue: Time.zone.local(2026, 5, 11, 8), fin_prévue: Time.zone.local(2026, 5, 11, 18))
    sign_in users(:hidalgo)

    travel_to Time.zone.local(2026, 10, 26, 12) do
      get home_url
    end

    assert_equal [{ service: 'Informatique', adherent: 'Weil Ariel', du: '2026-01-01', au: '2026-12-31',
                    conventionnees: 100.0, consommees: 6.0, prevues: 0.0 }], assigns(:conventions)
  end

  # ==================== TESTS CRITIQUES ====================
  # Les annonces de la page d'accueil suivent la visibilité des canaux : les services de l'utilisateur,
  # jamais une autre organisation, rien pour un adhérent ; et un id de service peut être celui d'un utilisateur.
  test 'la page d’accueil porte les trois dernières annonces visibles, de la plus récente à la plus ancienne (critique)' do
    sign_in users(:hidalgo)

    get home_url

    assert_equal [messages(:annonce_informatique), messages(:annonce_générale_paris), messages(:annonce_technique)],
                 assigns(:annonces)
  end

  test 'la page d’accueil d’un adhérent ne porte aucune annonce (critique)' do
    sign_in users(:weil)

    get home_url

    assert_empty assigns(:annonces)
  end

  test 'les discussions de la page d’accueil ignorent les annonces portant l’id de l’utilisateur (critique)' do
    sign_in users(:martin_technique_paris)

    get home_url

    assert_empty assigns(:discussions)
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'la page d’accueil porte les trois discussions les plus récentes qui ont un message non lu' do
    hidalgo = users(:hidalgo)
    sign_in hidalgo
    %i[weil martin_technique_paris manager_paris administrateur_paris].each.with_index(1) do |expéditeur, jour|
      Message.create!(from_user: users(expéditeur), to_user: hidalgo, message: 'Bonjour',
                      created_at: Time.zone.local(2026, 3, jour, 9))
    end

    get home_url

    assert_equal [users(:administrateur_paris), users(:manager_paris), users(:martin_technique_paris)],
                 assigns(:discussions).map { |discussion| discussion[:user] }
  end

  test 'la page d’accueil est affichée quand l’auteur d’une annonce a disparu' do
    sign_in users(:michael_jackson)

    get home_url

    assert_response :success
    assert_includes assigns(:annonces), messages(:annonce_d_un_auteur_disparu)
  end

  test 'la page météo est affichée avec des prévisions' do
    sign_in users(:hidalgo)

    get meteo_url

    assert_response :success
    assert assigns(:forecasts).present?
  end

  test 'la météo d’un jour valide est retournée en JSON avec sa prévision et son libellé' do
    sign_in users(:hidalgo)

    get meteo_by_day_url(day: 0)

    assert_response :success
    body = JSON.parse(response.body)
    assert body['forecast'].present?
    assert_equal 'Peu nuageux', body['weather'] # code weather 1 dans la fixture
  end

  test 'la météo d’un jour hors bornes est un JSON vide' do
    sign_in users(:hidalgo)

    get meteo_by_day_url(day: 99)

    assert_response :success
    assert_equal({}, JSON.parse(response.body))
  end

  private

  # Le seuil de l'assistant est de 10 interventions planifiées (hors pointages).
  def cree_interventions_planifiees(nombre)
    nombre.times do |i|
      jour = Date.new(2024, 2, 1) + i
      Intervention.create!(
        description: "Intervention planifiée #{i}",
        adherent: users(:weil),
        service: services(:technique),
        workflow_state: 'nouveau',
        début_prévue: jour + 8.hours,
        fin_prévue: jour + 10.hours,
        slug: SecureRandom.uuid
      )
    end
  end
end
