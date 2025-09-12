# frozen_string_literal: true

require_relative 'ff1/version'
require_relative 'ff1/modes'
require_relative 'ff1/cipher'

# Auto-load ActiveRecord integration when ActiveRecord is available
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
  
  # Auto-load when ActiveRecord is detected
  if defined?(::ActiveRecord)
    load_active_record_integration!
  end
end

# FF1 Format Preserving Encryption
#
# A Ruby implementation of NIST SP 800-38G FF1 algorithm with dual-mode operation.
# Provides both reversible encryption (standard FPE) and irreversible encryption
# (secure deletion while maintaining format and relationships).
#
# @example Basic Usage
#   key = SecureRandom.bytes(32)
#
#   # Reversible mode (can decrypt)
#   cipher = FF1::Cipher.new(key, 10, FF1::Modes::REVERSIBLE)
#   encrypted = cipher.encrypt("1234567890")
#   decrypted = cipher.decrypt(encrypted)  # => "1234567890"
#
#   # Irreversible mode (cannot decrypt - for GDPR compliance)
#   secure_cipher = FF1::Cipher.new(key, 10, FF1::Modes::IRREVERSIBLE)
#   secured = secure_cipher.encrypt("1234567890")
#   # secure_cipher.decrypt(secured)  # Raises FF1::Error
#
# @see https://csrc.nist.gov/publications/detail/sp/800-38g/final NIST SP 800-38G
# @see https://rubygems.org/gems/ff1 RubyGems Page
#
module FF1
  # Base error class for all FF1-related errors
  class Error < StandardError; end
end
