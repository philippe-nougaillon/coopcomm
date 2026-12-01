# frozen_string_literal: true

namespace :newsletter do
  desc 'Pousser vers la liste Brevo les adresses de la table newsletters, à lancer avant de supprimer la table'
  task push_to_brevo: :environment do
    abort 'BREVO_API_KEY ou BREVO_LIST_ID manque : rien n’a été poussé.' unless BrevoNewsletter.configured?

    emails = ActiveRecord::Base.connection.select_values('SELECT email FROM newsletters ORDER BY id').compact_blank
    failed = emails.reject { |email| BrevoNewsletter.subscribe(email) }

    puts "#{emails.size - failed.size} adresse(s) sur #{emails.size} poussée(s) vers Brevo."
    abort "Refusée(s) par Brevo ou sans réponse, à relancer ou à corriger : #{failed.join(', ')}" if failed.any?
  end
end
