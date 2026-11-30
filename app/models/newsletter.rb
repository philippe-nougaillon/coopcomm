# frozen_string_literal: true

class Newsletter < ApplicationRecord
  extend FriendlyId
  friendly_id :slug_candidates, use: :slugged

  validates :email, uniqueness: { case_sensitive: false }

  private

  def slug_candidates
    [SecureRandom.uuid]
  end

  triable_par 'newsletters.created_at' => :brut, 'newsletters.email' => :texte
end
