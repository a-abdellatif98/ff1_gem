# frozen_string_literal: true

# Boots a real Rails application in a temporary directory, the way an app that
# adds ff1 to its Gemfile would. Runs in its own process: `bundle exec rspec spec_rails`.

ENV['RAILS_ENV'] = 'test'

require 'bundler/setup'
require 'rails'
require 'active_record/railtie'
require 'tmpdir'
require 'fileutils'
require 'logger'

APP_ROOT = Dir.mktmpdir('ff1_rails_app')
at_exit { FileUtils.rm_rf(APP_ROOT) }

FileUtils.mkdir_p(File.join(APP_ROOT, 'config'))
File.write(File.join(APP_ROOT, 'config', 'database.yml'), <<~YAML)
  test:
    adapter: sqlite3
    database: ":memory:"
YAML

module FF1TestApp
  class Application < Rails::Application
    config.root = APP_ROOT
    config.load_defaults Rails::VERSION::STRING.to_f
    config.eager_load = false
    config.logger = Logger.new(nil)
    config.secret_key_base = 'k' * 64
    config.active_record.encryption.primary_key = 'p' * 32
    config.active_record.encryption.deterministic_key = 'd' * 32
    config.active_record.encryption.key_derivation_salt = 's' * 32
    config.active_record.encryption.extend_queries = true
  end
end

# Bundler.require runs after the framework is loaded in a real app, so do the same.
require 'ff1'
require 'rails/generators'
require 'generators/ff1/install_generator'

# The app boots with the initializer that `rails generate ff1:install` writes.
FF1::Generators::InstallGenerator.start([], destination_root: APP_ROOT, quiet: true)

Rails.application.initialize!

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table :customers do |t|
    t.string :card_number
    t.string :iban
    t.text :notes
  end

  create_table :accounts do |t|
    t.string :account_number
    t.string :email
    t.datetime :deleted_at
    t.boolean :ff1_deleted, default: false
  end
end

class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
end

class Customer < ApplicationRecord
  encrypts :card_number, deterministic: true,
                         encryptor: FF1::Encryptor.new(radix: 10, tweak: 'customers.card_number')
  encrypts :iban, deterministic: true,
                  encryptor: FF1::Encryptor.new(radix: 36, letter_case: :upper, tweak: 'customers.iban')
  encrypts :notes

  validates :card_number, uniqueness: true
end

class Account < ApplicationRecord
  include FF1::ActiveRecord

  ff1_encrypt :account_number, radix: 10
  ff1_encrypt :email
end

RSpec.configure do |config|
  config.expect_with(:rspec) { |c| c.include_chain_clauses_in_custom_matcher_descriptions = true }
  config.mock_with(:rspec) { |m| m.verify_partial_doubles = true }
  config.around do |example|
    ActiveRecord::Base.transaction do
      example.run
      raise ActiveRecord::Rollback
    end
  end
end
