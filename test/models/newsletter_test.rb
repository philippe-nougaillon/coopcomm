# frozen_string_literal: true

require 'test_helper'

class NewsletterTest < ActiveSupport::TestCase
  test 'une adresse déjà abonnée est refusée quand elle est écrite avec une autre casse' do
    duplicate = Newsletter.new(email: newsletters(:bond).email.upcase)

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:email], 'est déjà utilisé(e)'
  end
end
