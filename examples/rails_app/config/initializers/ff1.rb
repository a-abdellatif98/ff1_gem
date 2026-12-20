# frozen_string_literal: true

# FF1 configuration for this example.
#
# Set FF1_KEY to 32 random bytes in a real application (for example from
# Rails credentials). The fallback below is a fixed, public key that only
# exists so this example works from a fresh clone in development and test.
# Never use it outside local development.
FF1::ActiveRecord.configure do |config|
  config.global_key = ENV['FF1_KEY']
  config.global_key ||= 'ff1-example-dev-key-0123456789ab' if Rails.env.local?
  config.default_mode = FF1::Modes::REVERSIBLE
end
