# frozen_string_literal: true

require_relative 'ff1/version'
require_relative 'ff1/modes'
require_relative 'ff1/cipher'

# Conditionally load ActiveRecord integration if ActiveRecord is available
begin
  require 'active_record'
  require_relative 'ff1/active_record'
rescue LoadError => e
  # ActiveRecord not available, skip the integration
  warn "FF1::ActiveRecord integration not loaded: #{e.message}" if $VERBOSE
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
