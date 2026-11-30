# frozen_string_literal: true

class SignUpConfirmedNotificationJob < ApplicationJob
  queue_as :default

  def perform(user)
    NotificationMailer.sign_up_confirmed(user).deliver_now if ENV['SUPER_ADMIN'].present?
  end
end
