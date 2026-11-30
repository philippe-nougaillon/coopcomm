# frozen_string_literal: true

class NewslettersController < ApplicationController
  before_action :is_user_authorized
  skip_before_action :authenticate_user!, only: %i[new]

  trie BrevoNewsletter, { 'created_at' => :brut, 'email' => :texte }, defaut: 'created_at', sens: :desc

  def index
    @subscribers = BrevoNewsletter.subscribers
    if @subscribers.nil?
      return redirect_to root_path, alert: 'La liste des inscrits à la newsletter est indisponible : ' \
                                           'Brevo ne répond pas ou n’est pas réglé sur cette instance.'
    end

    @subscribers = @subscribers.sort_by { |subscriber| subscriber[sort_column == 'email' ? :email : :created_at] }
    @subscribers.reverse! unless sort_column && sort_direction == 'asc'
    @blocked, @subscribers = @subscribers.partition { |subscriber| subscriber[:blocked] }

    respond_to do |format|
      format.html { @blocked.each { |contact| contact.merge!(BrevoNewsletter.blocking(contact[:email])) } }

      format.xls do
        xls_file = ExportToXls::Newsletters.call(@subscribers)
        send_data xls_file, filename: "Newsletters_#{l Date.today}.xls"
      end
    end
  end

  def destroy
    if BrevoNewsletter.unsubscribe(params[:email])
      redirect_back_or_to user_path(current_user), status: :see_other, notice: 'Utilisateur désinscrit de la newsletter.'
    else
      redirect_back_or_to user_path(current_user), status: :see_other,
                                                   alert: 'La désinscription n’a pas abouti, réessayez plus tard.'
    end
  end

  def new
    if (email = params['email'].presence)
      if BrevoNewsletter.subscribed?(email)
        result = 'Oups ! Il existe déjà une inscription pour cette adresse mail...'
      elsif BrevoNewsletter.subscribe(email)
        result = 'Votre inscription a bien été effectuée.'
        valid = true

        Events.instance.publish('create.newsletter', payload: { email: email }) unless Rails.env.development?
      else
        result = 'Oups ! Votre inscription n’a pas abouti, réessayez plus tard.'
      end

      render partial: 'pages/result_newsletter', locals: { result: result, valid: valid }
    else
      redirect_to root_path
    end
  end

  def destroy_blocked
    blocked = BrevoNewsletter.subscribers&.select { |subscriber| subscriber[:blocked] }

    if blocked && BrevoNewsletter.unsubscribe(*blocked.pluck(:email))
      redirect_to newsletters_path, status: :see_other, notice: 'Adresses bloquées retirées de la newsletter.'
    else
      redirect_to newsletters_path, status: :see_other, alert: 'Le retrait n’a pas abouti, réessayez plus tard.'
    end
  end

  private

  def is_user_authorized
    authorize params[:email] || :newsletter, policy_class: NewsletterPolicy
  end
end
