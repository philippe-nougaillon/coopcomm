# frozen_string_literal: true

require 'test_helper'
require_relative '../support/compte_aibbo'
require_relative '../support/premium_access'

class MessagerieControllerTest < ActionDispatch::IntegrationTest
  include CompteAibbo
  include PremiumAccess

  setup do
    @current_user = users(:hidalgo)

    @interlocutor_user = users(:bond)

    grant_premium(@current_user)
    sign_in @current_user
  end

  test 'la messagerie est affichée avec succès' do
    get messagerie_url
    assert_response :success
  end

  test 'les contacts de la messagerie ne proposent que les comptes actifs' do
    désactivé = users(:agent_discarded_paris)

    get messagerie_url
    assert_not_includes assigns(:users), désactivé

    désactivé.undiscard

    get messagerie_url
    assert_includes assigns(:users), désactivé
  end

  test 'les contacts de la messagerie présentent le groupe d’un rôle sans membre' do
    sign_in users(:nettoyeur_marseille)

    get messagerie_url

    assert_dom 'details div', text: 'Aucun administrateur'
  end

  test 'les contacts de la messagerie sont groupés par rôle, de l’administrateur à l’agent' do
    get messagerie_url

    assert_equal %w[Administrateur Manager Adhérent Agent], css_select('#users-list summary').map { |titre| titre.text.strip }
  end

  test 'un contact de la messagerie porte le nombre de ses messages non lus' do
    2.times { Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id) }

    get messagerie_url

    assert_dom '#users-list a[href=?] .pastille', messagerie_conversation_path(@interlocutor_user.slug), text: '2'
  end

  test 'le groupe d’un rôle porte le total des messages non lus de ses contacts' do
    2.times { Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id) }
    Message.create!(message: 'Bonjour', from_id: users(:martin_technique_paris).id, to_id: @current_user.id)

    get messagerie_url

    assert_dom '#users-list summary', text: /\AAgent\s+3\z/
  end

  test 'les messages privés portent le total des messages non lus' do
    2.times { Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id) }
    Message.create!(message: 'Bonjour', from_id: users(:manager_paris).id, to_id: @current_user.id)

    get messagerie_url

    assert_dom '#message-prive > summary .pastille', text: '3'
  end

  test 'les contacts d’un rôle sont rangés de la conversation la plus récente à la plus ancienne' do
    Message.create!(message: 'Bonjour', from_id: users(:agent_whatsapp).id, to_id: @current_user.id,
                    created_at: Time.zone.local(2026, 4, 3, 9))
    messages(:one).update!(created_at: Time.zone.local(2026, 4, 2, 9))
    Message.create!(message: 'Bonjour', from_id: @current_user.id, to_id: users(:nettoyage).id,
                    created_at: Time.zone.local(2026, 4, 1, 9))

    get messagerie_url

    assert_equal [users(:agent_whatsapp), users(:bond), users(:nettoyage)], assigns(:users).select(&:agent?).first(3)
  end

  test 'les contacts d’un rôle sans conversation suivent, par ordre alphabétique' do
    Message.create!(message: 'Bonjour', from_id: users(:nettoyage).id, to_id: @current_user.id,
                    created_at: Time.zone.local(2026, 4, 1, 9))

    get messagerie_url

    assert_equal [users(:martin_technique_paris), users(:agent_whatsapp), users(:électricité)],
                 assigns(:users).select(&:agent?).last(3)
  end

  test 'le contact AÏBBO est proposé sans mention premium à un compte premium' do
    get messagerie_url

    assert_dom 'a[href=?]', messagerie_conversation_path(users(:AIBBO).slug), text: /AÏBBO/
    assert_dom 'a[href=?]', messagerie_conversation_path(users(:AIBBO).slug), text: /Premium/, count: 0
  end

  test 'le contact AÏBBO est marqué premium pour un compte sans accès premium' do
    revoke_premium

    get messagerie_url

    assert_dom 'a[href=?]', messagerie_conversation_path(users(:AIBBO).slug), text: /AÏBBO.*\(Premium 👑\)/m
  end

  # ==================== TESTS CRITIQUES ====================
  # Un identifiant de service peut être celui d'un utilisateur : sans le genre, une annonce
  # passerait pour un message reçu. Les canaux et les annonces proposés dérivent des services, selon le rôle.
  test 'les discussions récentes ignorent les annonces portant l’id de l’utilisateur (critique)' do
    sign_in users(:martin_technique_paris)

    get messagerie_url

    assert_empty assigns(:discussions)
  end

  test 'la sidebar propose à un manager les annonces de ses seuls services (critique)' do
    get messagerie_url

    assert_equal [services(:informatique), services(:service_paris), services(:technique)], assigns(:services_annonces).to_a
  end

  test 'la sidebar propose à un administrateur les annonces de tous les services de son organisation (critique)' do
    sign_in users(:administrateur_paris)

    get messagerie_url

    assert_includes assigns(:services_annonces), services(:secretariat)
    assert_not_includes assigns(:services_annonces), services(:service_marseille)
  end

  test 'la sidebar ne propose aucune annonce à un adhérent (critique)' do
    sign_in users(:weil)

    get messagerie_url

    assert_nil assigns(:services_annonces)
  end

  test 'une annonce portant l’id d’un contact ne le fait pas remonter dans les contacts (critique)' do
    messages(:one).update!(created_at: messages(:annonce_piège).created_at - 1.day)

    get messagerie_url

    assert_equal [users(:bond), users(:martin_technique_paris), users(:agent_whatsapp), users(:électricité), users(:nettoyage)],
                 assigns(:users).select(&:agent?)
  end

  test 'l’accueil de la messagerie propose à un manager la dernière annonce de chacun de ses seuls services, la plus récente en tête (critique)' do
    get messagerie_url

    assert_equal [messages(:annonce_informatique), messages(:annonce_technique), messages(:annonce_service_paris)],
                 assigns(:annonces).to_a
  end

  test 'l’accueil de la messagerie ne propose que la plus récente des annonces d’un service (critique)' do
    plus_récente = Message.annonce.create!(message: 'Coupure du réseau', from_id: @current_user.id,
                                           to_id: services(:technique).id, created_at: Time.zone.local(2026, 3, 10, 9))

    get messagerie_url

    assert_equal [plus_récente, messages(:annonce_informatique), messages(:annonce_service_paris)], assigns(:annonces).to_a
  end

  test 'l’accueil de la messagerie propose à un administrateur la dernière annonce de chaque service de son organisation (critique)' do
    sign_in users(:administrateur_paris)

    get messagerie_url

    assert_equal [messages(:annonce_piège), messages(:annonce_informatique), messages(:annonce_secretariat),
                  messages(:annonce_technique), messages(:annonce_service_paris)], assigns(:annonces).to_a
  end

  test 'l’accueil de la messagerie ne propose aucune annonce à un adhérent (critique)' do
    sign_in users(:weil)

    get messagerie_url

    assert_empty assigns(:annonces)
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'l’accueil de la messagerie est affiché quand l’auteur d’une annonce a disparu' do
    sign_in users(:michael_jackson)

    get messagerie_url

    assert_response :success
    assert_equal [messages(:annonce_d_un_auteur_disparu)], assigns(:annonces).to_a
  end

  test 'l’accueil de la messagerie porte aussi les discussions sans message non lu' do
    get messagerie_url

    assert_equal [[users(:bond), 0]], assigns(:discussions).map { |discussion| discussion.values_at(:user, :unread_count) }
  end

  test 'une discussion de l’accueil de la messagerie porte le nombre de ses messages non lus' do
    2.times { Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id) }

    get messagerie_url

    assert_dom 'a.card[href=?] .pastille', messagerie_conversation_path(@interlocutor_user.slug), text: '2'
  end

  test 'une conversation est affichée avec succès' do
    get messagerie_conversation_url(@interlocutor_user.slug)
    assert_response :success
  end

  test 'une conversation avec soi-même ramène à la messagerie' do
    get messagerie_conversation_url(@current_user.slug)
    assert_redirected_to messagerie_path
  end

  test 'une conversation avec un interlocuteur inconnu ramène à la messagerie' do
    get messagerie_conversation_url(to_user_slug: 0)
    assert_redirected_to messagerie_path
  end

  test 'une conversation avec un agent est affichée avec succès' do
    get messagerie_conversation_url(users(:bond).slug)

    assert_response :success
  end

  test 'une conversation avec un manager est affichée avec succès' do
    get messagerie_conversation_url(users(:manager_paris).slug)

    assert_response :success
  end

  test 'une conversation avec un administrateur est affichée avec succès' do
    get messagerie_conversation_url(users(:administrateur_paris).slug)

    assert_response :success
  end

  test 'une conversation avec un adhérent est affichée avec succès' do
    get messagerie_conversation_url(users(:patrick_adherent_paris).slug)

    assert_response :success
  end

  test 'une réponse d’AÏBBO est affichée mise en forme dans la conversation' do
    reponse = Message.create!(from_user: users(:AIBBO), to_user: @current_user, message: "**Six** interventions :\n- une taille de haie")

    get messagerie_conversation_url(users(:AIBBO).slug)

    assert_dom "#message_#{reponse.id} strong", text: 'Six'
    assert_dom "#message_#{reponse.id} li", text: 'une taille de haie'
  end

  test 'le message d’une personne est affiché tel qu’elle l’a écrit, sans mise en forme' do
    message = Message.create!(from_user: @interlocutor_user, to_user: @current_user, message: 'Rendez-vous à **8 h**')

    get messagerie_conversation_url(@interlocutor_user.slug)

    assert_dom "#message_#{message.id} p", text: 'Rendez-vous à **8 h**'
    assert_dom "#message_#{message.id} strong", count: 0
  end

  test 'une conversation avec AÏBBO propose ses niveaux de réflexion, équilibré par défaut' do
    get messagerie_conversation_url(users(:AIBBO).slug)

    assert_equal %w[rapide équilibré approfondi], css_select('select[name=niveau] option').map { |option| option['value'] }
    assert_dom 'select[name=niveau] option[selected]', text: 'Équilibré'
  end

  test 'une conversation avec une personne ne propose aucun niveau de réflexion' do
    get messagerie_conversation_url(@interlocutor_user.slug)

    assert_dom 'select[name=niveau]', count: 0
  end

  # ==================== TESTS CRITIQUES ====================

  test 'une conversation avec un utilisateur d’une autre organisation ramène à la messagerie (critique)' do
    get messagerie_conversation_url(to_user_slug: users(:manager_marseille).slug)

    assert_redirected_to messagerie_path
  end

  test 'une conversation ignore les annonces portant l’id de l’interlocuteur (critique)' do
    get messagerie_conversation_url(users(:martin_technique_paris).slug)

    assert_empty assigns(:messages)
  end

  test 'une conversation avec AÏBBO est refusée à un compte sans accès premium, sans message d’accueil (critique)' do
    revoke_premium

    assert_no_difference('Message.count') do
      get messagerie_conversation_url(users(:AIBBO).slug)
    end

    assert_redirected_to root_path
    assert_equal "Vous n'êtes pas autorisé à effectuer cette action.", flash[:alert]
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'les messages non lus de la conversation ouverte ne comptent ni dans la pastille de la messagerie ni sur leur contact' do
    2.times { Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id) }
    Message.create!(message: 'Bonjour', from_id: users(:manager_paris).id, to_id: @current_user.id)

    get messagerie_conversation_url(@interlocutor_user.slug)

    assert_dom 'a[title=?]', 'Messagerie', text: '1', count: 2
    assert_dom '#users-list a[href=?] .pastille', messagerie_conversation_path(@interlocutor_user.slug), count: 0
    assert_dom '#users-list a[href=?] .pastille', messagerie_conversation_path(users(:manager_paris).slug), text: '1'
  end

  test 'un message envoyé à un interlocuteur est créé' do
    assert_difference('Message.count') do
      post messagerie_send_message_url, params: {
        message: 'Bonjour',
        to_user_slug: @interlocutor_user.slug
      }
    end

    assert_response :success
  end

  test 'un message envoyé à soi-même n’est pas créé' do
    assert_no_difference('Message.count') do
      post messagerie_send_message_url, params: {
        message: 'Bonjour moi-même',
        to_user_slug: @current_user.slug
      }
    end

    assert_response :success
  end

  test 'un message envoyé à AÏBBO lui est transmis avec le niveau de réflexion choisi' do
    post messagerie_send_message_url, params: { message: 'Combien d’interventions ?', to_user_slug: users(:AIBBO).slug, niveau: 'approfondi' }

    assert_enqueued_with(job: RepondreAibboJob, args: [@current_user, Message.last, 'approfondi'])
  end

  test 'un message envoyé à AÏBBO avec un niveau de réflexion inconnu lui est transmis sans niveau' do
    post messagerie_send_message_url, params: { message: 'Combien d’interventions ?', to_user_slug: users(:AIBBO).slug, niveau: 'inconnu' }

    assert_enqueued_with(job: RepondreAibboJob, args: [@current_user, Message.last, nil])
  end

  # ==================== TESTS CRITIQUES ====================

  test 'un message envoyé à un utilisateur d’une autre organisation n’est pas créé (critique)' do
    assert_no_difference('Message.count') do
      post messagerie_send_message_url, params: {
        message: 'fuite ?',
        to_user_slug: users(:manager_marseille).slug
      }
    end
  end

  test 'un message envoyé à AÏBBO par un compte sans accès premium n’est ni créé ni transmis (critique)' do
    revoke_premium

    assert_no_difference('Message.count') do
      assert_no_enqueued_jobs only: RepondreAibboJob do
        post messagerie_send_message_url, params: { message: 'Combien d’interventions ?', to_user_slug: users(:AIBBO).slug }
      end
    end
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'un message dont on est le destinataire est marqué lu' do
    message = Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id)

    post messagerie_mark_as_read_url, params: { id: message.id }

    assert_response :success
    assert_not_nil message.reload.read_at
  end

  test 'un message destiné à un autre utilisateur reste non lu' do
    message = Message.create!(message: 'Pas pour moi', from_id: @current_user.id, to_id: @interlocutor_user.id)

    post messagerie_mark_as_read_url, params: { id: message.id }

    assert_response :success
    assert_nil message.reload.read_at
  end

  test 'un message déjà lu garde sa date de lecture' do
    message = Message.create!(message: 'Déjà lu', from_id: @interlocutor_user.id, to_id: @current_user.id,
                              read_at: 2.days.ago)
    lu_le = message.read_at

    post messagerie_mark_as_read_url, params: { id: message.id }

    assert_response :success
    assert_equal lu_le.to_i, message.reload.read_at.to_i
  end

  test 'une annonce portant l’id du lecteur reste sans date de lecture (critique)' do
    sign_in users(:martin_technique_paris)

    post messagerie_mark_as_read_url, params: { id: messages(:annonce_piège).id }

    assert_response :success
    assert_nil messages(:annonce_piège).reload.read_at
  end

  test 'la recherche de contact sans requête propose les contacts, sans soi-même' do
    post messagerie_search_contact_url

    assert_response :success
    assert_includes assigns(:users), @interlocutor_user
    assert_not_includes assigns(:users), @current_user
  end

  test 'la recherche de contact par nom ne propose que les contacts correspondants' do
    post messagerie_search_contact_url, params: { query: 'Bond' }

    assert_response :success
    assert_includes assigns(:users), @interlocutor_user
    assert_not_includes assigns(:users), users(:martin_technique_paris)
  end

  test 'la recherche de contact par prénom propose les contacts correspondants' do
    post messagerie_search_contact_url, params: { query: 'James' }

    assert_response :success
    assert_includes assigns(:users), @interlocutor_user
  end

  test 'la recherche de contact ne propose que les comptes actifs' do
    désactivé = users(:agent_discarded_paris)

    post messagerie_search_contact_url, params: { query: désactivé.nom }
    assert_not_includes assigns(:users), désactivé

    désactivé.undiscard

    post messagerie_search_contact_url, params: { query: désactivé.nom }
    assert_includes assigns(:users), désactivé
  end

  test 'la recherche de contact porte le nombre de messages non lus du contact' do
    Message.create!(message: 'Bonjour', from_id: @interlocutor_user.id, to_id: @current_user.id)

    post messagerie_search_contact_url, params: { query: 'Bond' }

    assert_dom 'a[href=?] .pastille', messagerie_conversation_path(@interlocutor_user.slug), text: '1'
  end

  test 'la recherche de contact range les contacts trouvés de la conversation la plus récente à la plus ancienne' do
    Message.create!(message: 'Bonjour', from_id: users(:nettoyage).id, to_id: @current_user.id,
                    created_at: Time.zone.local(2026, 4, 1, 9))

    post messagerie_search_contact_url, params: { query: 'Team' }

    assert_equal [users(:nettoyage), users(:électricité)], assigns(:users).to_a
  end

  test 'les annonces générales sont affichées avec succès' do
    get messagerie_annonces_url

    assert_response :success
  end

  test 'les annonces d’un service sont affichées avec succès' do
    get messagerie_annonces_url(service_slug: services(:technique).slug)

    assert_response :success
  end

  test 'les annonces d’un service inconnu ramènent à la messagerie' do
    get messagerie_annonces_url(service_slug: 'inconnu')

    assert_redirected_to messagerie_path
  end

  test 'la page des annonces d’un service écoute le flux de ce service' do
    get messagerie_annonces_url(service_slug: services(:technique).slug)

    assert_equal "annonces_service_#{services(:technique).id}", assigns(:flux)
  end

  test 'un manager peut publier dans les annonces de son service' do
    get messagerie_annonces_url(service_slug: services(:technique).slug)

    assert assigns(:peut_ecrire)
  end

  test 'un manager ne peut pas publier d’annonce générale' do
    get messagerie_annonces_url

    assert_not assigns(:peut_ecrire)
  end

  test 'un agent ne peut pas publier dans les annonces de son service' do
    sign_in users(:bond)

    get messagerie_annonces_url(service_slug: services(:technique).slug)

    assert_not assigns(:peut_ecrire)
  end

  # ==================== TESTS CRITIQUES ====================
  # Un canal d'annonces est un service : chacun ne lit que les siens, l'administrateur tous ceux de
  # son organisation, jamais ceux d'une autre organisation ; un adhérent n'en lit aucun.
  test 'les annonces générales affichées sont celles de l’organisation, sans celles d’une autre (critique)' do
    get messagerie_annonces_url

    assert_equal [messages(:annonce_générale_paris)], assigns(:messages).to_a
  end

  test 'les annonces d’un service affichées sont les siennes, sans les messages portant son id (critique)' do
    get messagerie_annonces_url(service_slug: services(:technique).slug)

    assert_equal [messages(:annonce_technique)], assigns(:messages).to_a
  end

  test 'les annonces d’un service d’une autre organisation ramènent à la messagerie (critique)' do
    get messagerie_annonces_url(service_slug: services(:service_marseille).slug)

    assert_redirected_to messagerie_path
  end

  test 'les annonces d’un service dont le manager n’est pas membre sont refusées (critique)' do
    get messagerie_annonces_url(service_slug: services(:secretariat).slug)

    assert_redirected_to root_path
    assert_equal "Vous n'êtes pas autorisé à effectuer cette action.", flash[:alert]
  end

  test 'les annonces d’un service de son organisation sont affichées à un administrateur qui n’en est pas membre (critique)' do
    sign_in users(:administrateur_paris)

    get messagerie_annonces_url(service_slug: services(:secretariat).slug)

    assert_response :success
  end

  test 'les annonces sont refusées à un adhérent (critique)' do
    sign_in users(:weil)

    get messagerie_annonces_url(service_slug: services(:technique).slug)

    assert_redirected_to root_path
  end

  test 'une annonce publiée par un manager dans son service est créée (critique)' do
    assert_difference('Message.annonce.count') do
      post messagerie_send_annonce_url, params: { message: 'Réunion vendredi', service_slug: services(:technique).slug }
    end

    assert_response :success
    annonce = Message.annonce.find_by(message: 'Réunion vendredi')
    assert_equal [@current_user.id, services(:technique).id], [annonce.from_id, annonce.to_id]
  end

  test 'une annonce générale publiée par un administrateur est créée (critique)' do
    sign_in users(:administrateur_paris)

    assert_difference('Message.annonce_générale.count') do
      post messagerie_send_annonce_url, params: { message: 'Fermeture le 15' }
    end

    assert_equal organisations(:mairie_paris).id, Message.annonce_générale.find_by(message: 'Fermeture le 15').to_id
  end

  test 'une annonce générale publiée par un manager n’est pas créée (critique)' do
    assert_no_difference('Message.count') do
      post messagerie_send_annonce_url, params: { message: 'Fermeture le 15' }
    end

    assert_redirected_to root_path
  end

  test 'une annonce publiée par un manager dans un service dont il n’est pas membre n’est pas créée (critique)' do
    assert_no_difference('Message.count') do
      post messagerie_send_annonce_url, params: { message: 'Permanence', service_slug: services(:secretariat).slug }
    end

    assert_redirected_to root_path
  end

  test 'une annonce publiée par un agent n’est pas créée (critique)' do
    sign_in users(:bond)

    assert_no_difference('Message.count') do
      post messagerie_send_annonce_url, params: { message: 'Réunion', service_slug: services(:technique).slug }
    end

    assert_redirected_to root_path
  end

  test 'une annonce publiée dans un service d’une autre organisation n’est pas créée (critique)' do
    assert_no_difference('Message.count') do
      post messagerie_send_annonce_url, params: { message: 'fuite ?', service_slug: services(:service_marseille).slug }
    end

    assert_redirected_to messagerie_path
  end

  # ==================== /TESTS CRITIQUES ====================

  test 'une annonce vide n’est pas créée' do
    assert_no_difference('Message.count') do
      post messagerie_send_annonce_url, params: { message: '', service_slug: services(:technique).slug }
    end

    assert_response :success
  end
end
