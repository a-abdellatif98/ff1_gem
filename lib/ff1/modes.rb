# frozen_string_literal: true

module FF1
  # FF1 Encryption Modes
  # 
  # Provides two distinct modes of operation for different security requirements:
  # - Reversible: Standard encryption that can be decrypted
  # - Irreversible: Secure "deletion" while maintaining data relationships
  #
  module Modes
    # Normal reversible encryption mode
    # 
    # - Can decrypt back to original plaintext
    # - Use for active business data that needs to be accessed
    # - Standard FF1 algorithm implementation
    # - Perfect for payment processing, customer service, reporting
    #
    REVERSIBLE = :reversible

    # Irreversible encryption mode
    # 
    # - Cannot decrypt back to original (mathematically impossible)
    # - Maintains format and data relationships 
    # - Use for GDPR "right to be forgotten" compliance
    # - Perfect for secure data deletion, employee termination, account closure
    # - Even with the key, original data cannot be recovered
    #
    IRREVERSIBLE = :irreversible
  end
end
