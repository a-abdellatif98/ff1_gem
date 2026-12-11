# frozen_string_literal: true

module FF1
  # Operating modes for FF1::Cipher.
  module Modes
    # Standard FF1 format-preserving encryption: deterministic and decryptable with the key.
    REVERSIBLE = :reversible

    # Keyed one-way hash into the same format (HMAC-SHA256 based pseudonymization).
    # It cannot be decrypted, but it is NOT anonymization: whoever holds the key can
    # recompute outputs for guessed inputs, and distinct inputs can map to the same output.
    ONE_WAY = :one_way

    # Deprecated name for ONE_WAY, kept so 1.x configuration still loads.
    IRREVERSIBLE = :irreversible

    DEPRECATION_MESSAGE = 'FF1: mode :irreversible is deprecated, use :one_way (FF1::Modes::ONE_WAY). ' \
                          'It is a keyed one-way hash, see the README section "One-way mode".'

    class << self
      def normalize(mode)
        case mode&.to_sym
        when REVERSIBLE then REVERSIBLE
        when ONE_WAY then ONE_WAY
        when IRREVERSIBLE
          warn_irreversible_deprecated
          ONE_WAY
        else
          raise FF1::Error, "Unknown mode #{mode.inspect}, expected :reversible or :one_way"
        end
      end

      def one_way?(mode)
        normalize(mode) == ONE_WAY
      end

      private

      def warn_irreversible_deprecated
        return if @irreversible_warned

        @irreversible_warned = true
        warn(DEPRECATION_MESSAGE)
      end
    end
  end
end
