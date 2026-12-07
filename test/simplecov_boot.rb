# frozen_string_literal: true

require 'simplecov'

SimpleCov.start 'rails' do
  group 'Components', 'app/components'
  group 'Mailboxes', 'app/mailboxes'
  group 'Policies', 'app/policies'
  group 'PDFs', 'app/pdfs'
  group 'Services', 'app/services'
  group 'Subscriptions', 'app/subscriptions'
end
