# frozen_string_literal: true

# L'IA est réservée au super-administrateur : `grant_premium` l'ouvre aux comptes donnés, et SUPER_ADMIN
# est restaurée après chaque test (héritée du poste, elle marcherait en local et casserait en CI).
module PremiumAccess
  def self.included(base)
    base.setup { @super_admin_before = ENV.fetch('SUPER_ADMIN', nil) }
    base.teardown { ENV['SUPER_ADMIN'] = @super_admin_before }
  end

  def grant_premium(*users)
    ENV['SUPER_ADMIN'] = users.map(&:email).join(',')
  end

  def revoke_premium
    ENV['SUPER_ADMIN'] = nil
  end
end
