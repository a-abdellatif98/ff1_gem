# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

# CI sets RAILS_VERSION (e.g. "8.1") to test each supported Rails line.
if (rails_version = ENV.fetch('RAILS_VERSION', nil))
  gem 'activerecord', "~> #{rails_version}.0"
  gem 'railties', "~> #{rails_version}.0"
end
