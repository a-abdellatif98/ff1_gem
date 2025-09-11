module FF1
  # Encryption modes for different use cases
  module Modes
    # Normal reversible encryption - can decrypt back to original
    REVERSIBLE = :reversible

    # Irreversible encryption - maintains format and relationships but cannot decrypt
    # Useful for GDPR "right to be forgotten" compliance
    IRREVERSIBLE = :irreversible
  end
end
