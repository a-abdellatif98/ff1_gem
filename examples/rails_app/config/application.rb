# frozen_string_literal: true

require_relative 'boot'

require 'rails'
require 'active_model/railtie'
require 'active_record/railtie'
require 'action_controller/railtie'

# Require the gems listed in the Gemfile, which loads ff1.
Bundler.require(*Rails.groups)

module RailsApp
  # Rails application definition for the ff1 example app.
  class Application < Rails::Application
    config.load_defaults 8.0
    config.eager_load = false
  end
end
