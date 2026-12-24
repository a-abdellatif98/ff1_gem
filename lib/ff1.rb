# frozen_string_literal: true

# NIST SP 800-38G FF1 format-preserving encryption, FF3-1 for existing FF3-1 data, a keyed one-way mode
# and an optional ActiveRecord integration.
#
# @see https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-38G.pdf NIST SP 800-38G
module FF1
  class Error < StandardError; end
end

require_relative 'ff1/version'
require_relative 'ff1/modes'
require_relative 'ff1/hidden_keys'
require_relative 'ff1/numeral_string'
require_relative 'ff1/cipher'
require_relative 'ff1/ff31_cipher'

module FF1
  def self.load_active_record_integration!
    return if defined?(@@active_record_loaded) && @@active_record_loaded

    begin
      require_relative 'ff1/active_record'
      @@active_record_loaded = true
    rescue LoadError => e
      warn "FF1::ActiveRecord integration failed to load: #{e.message}" if $VERBOSE
      @@active_record_loaded = false
    end
  end

  load_active_record_integration! if defined?(::ActiveRecord)
end
