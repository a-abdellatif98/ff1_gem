# frozen_string_literal: true

module FF1
  # An encryptor for Rails' built-in ActiveRecord::Encryption, so `encrypts` stores
  # FF1 ciphertext with the same length and alphabet as the plaintext.
  #
  #   class Customer < ApplicationRecord
  #     encrypts :card_number, deterministic: true,
  #                            encryptor: FF1::Encryptor.new(radix: 10, tweak: 'customers.card_number')
  #   end
  #
  # The key comes from Rails' key provider (the deterministic key when deterministic: true).
  # FF1 is unauthenticated, so a wrong key decrypts to a wrong value instead of failing:
  # key providers with several keys or envelope encryption are rejected for that reason.
  class Encryptor
    include HiddenKeys

    FORMAT_CHECK_KEY = ("\0" * 16).freeze

    attr_reader :radix, :alphabet, :letter_case, :tweak

    # @param radix [Integer] 2..65536; defaults to the alphabet's length when one is given
    # @param alphabet [String, nil] one character per numeral, see FF1::Cipher
    # @param letter_case [Symbol] :auto, :lower or :upper, see FF1::Cipher
    # @param tweak [String] public per-column value; give each column its own so equal values don't match across columns
    def initialize(radix: nil, alphabet: nil, letter_case: :auto, tweak: '')
      radix ||= alphabet&.length || 10
      @format = FF1::Cipher.new(FORMAT_CHECK_KEY, radix, alphabet: alphabet, letter_case: letter_case)
      @radix = radix
      @alphabet = alphabet
      @letter_case = letter_case
      @tweak = tweak.to_s.dup.freeze
      @ciphers = {}
      @mutex = Mutex.new
      freeze
    end

    def encrypt(clear_text, key_provider: default_key_provider, cipher_options: {})
      cipher_for(key_provider).encrypt(clear_text.to_s, @tweak)
    rescue FF1::Error => e
      raise ::ActiveRecord::Encryption::Errors::Encryption, e.message
    end

    def decrypt(encrypted_text, key_provider: default_key_provider, cipher_options: {})
      cipher_for(key_provider).decrypt(encrypted_text.to_s, @tweak)
    rescue FF1::Error => e
      raise ::ActiveRecord::Encryption::Errors::Decryption, e.message
    end

    # FF1 ciphertext looks like any other value in the same format, so this only checks the format.
    def encrypted?(text)
      return false unless text.is_a?(String)

      @format.decrypt(text, @tweak)
      true
    rescue FF1::Error
      false
    end

    def binary?
      false
    end

    private

    def inspected_attributes
      %i[radix letter_case tweak]
    end

    def default_key_provider
      ::ActiveRecord::Encryption.key_provider
    end

    def cipher_for(key_provider)
      secret = single_secret(key_provider)
      @mutex.synchronize do
        @ciphers[secret] ||= FF1::Cipher.new(secret, @radix, alphabet: @alphabet, letter_case: @letter_case)
      end
    end

    def single_secret(key_provider)
      key = key_provider.encryption_key
      if key.public_tags.encrypted_data_key
        raise ::ActiveRecord::Encryption::Errors::Configuration,
              'FF1::Encryptor does not support envelope encryption: the data key must be the same for every value'
      end

      keys = key_provider.decryption_keys(::ActiveRecord::Encryption::Message.new)
      if keys.length > 1
        raise ::ActiveRecord::Encryption::Errors::Configuration,
              'FF1::Encryptor needs exactly one key: FF1 cannot tell which key encrypted a value, ' \
              'so re-encrypt the column to rotate keys'
      end

      key.secret
    end
  end
end
