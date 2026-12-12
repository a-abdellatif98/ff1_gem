# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rspec/core/rake_task'

RSpec::Core::RakeTask.new(:spec)

# Boots a real Rails app, so it runs in its own process.
RSpec::Core::RakeTask.new('spec:rails') { |t| t.pattern = 'spec_rails/**/*_spec.rb' }

task default: %i[spec spec:rails]
