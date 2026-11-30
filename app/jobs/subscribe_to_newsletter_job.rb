# frozen_string_literal: true

class SubscribeToNewsletterJob < ApplicationJob
  queue_as :default
  retry_on BrevoNewsletter::Unavailable, wait: :polynomially_longer, attempts: 5

  def perform(email)
    raise BrevoNewsletter::Unavailable unless BrevoNewsletter.subscribe(email)
  end
end
