# frozen_string_literal: true

require 'spec_helper'

# Keeps the files that name the version in step with FF1::VERSION, so a release PR can't miss one.
RSpec.describe 'Release metadata' do
  root = File.expand_path('..', __dir__)
  read = ->(name) { File.read(File.join(root, name), encoding: 'UTF-8') }
  major_minor = FF1::VERSION.split('.').first(2).join('.')

  it "has the README install line at '~> #{major_minor}'" do
    expect(read.call('README.md')).to include("gem 'ff1', '~> #{major_minor}'")
  end

  it "has a CHANGELOG section for #{FF1::VERSION}" do
    expect(read.call('CHANGELOG.md')).to match(/^## \[#{Regexp.escape(FF1::VERSION)}\] - \d{4}-\d{2}-\d{2}$/)
  end

  it "has ff1 (#{FF1::VERSION}) in Gemfile.lock" do
    expect(read.call('Gemfile.lock')).to include("    ff1 (#{FF1::VERSION})\n")
  end
end
