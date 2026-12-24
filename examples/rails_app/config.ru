# frozen_string_literal: true

# This file is used by the `rails` command and by Unicorn and Puma.
require_relative 'config/environment'

run Rails.application
Rails.application.load_server
