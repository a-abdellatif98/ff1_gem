# frozen_string_literal: true

module FF1
  module ActiveRecord
    # Base functionality for FF1 ActiveRecord integration
    module Base
      extend ActiveSupport::Concern if defined?(ActiveSupport::Concern)

      # Thread-safe cipher cache
      if defined?(Concurrent::Hash)
        CIPHER_CACHE = Concurrent::Hash.new 
      else
        CIPHER_CACHE = {}
      end

      private

      # Get or create a cipher for the given column configuration
      def get_cipher_for_column(column, mode = nil)
        config = ff1_config[column.to_sym]
        return nil unless config

        mode ||= config[:mode]
        key = config[:key] || FF1::ActiveRecord.configuration.global_key
        radix = config[:radix] || determine_radix_for_column(column)

        raise FF1::Error, "No encryption key provided for column #{column}" unless key

        cache_key = [self.class.name, column, mode, key.hash, radix, config[:alphabet], config[:letter_case]].join(':')

        # Ciphers are immutable, so one cached instance is safe to share between threads.
        Base::CIPHER_CACHE[cache_key] ||= FF1::Cipher.new(
          key, radix, mode, alphabet: config[:alphabet], letter_case: config[:letter_case] || :auto
        )
      end

      # Numeric columns use radix 10; other columns go through text mode, which ignores the radix.
      def determine_radix_for_column(column)
        column_type = self.class.columns_hash[column.to_s]&.type
        %i[integer bigint decimal].include?(column_type) ? 10 : FF1::Cipher::TEXT_RADIX
      end

      # String and text columns use text mode unless an alphabet or a radix other than 256
      # asks for format-preserving output (radix 256 meant text mode in 1.x and still does).
      def ff1_text_mode?(column)
        config = ff1_config[column.to_sym]
        return false if config[:alphabet]
        return false if config[:radix] && config[:radix] != FF1::Cipher::TEXT_RADIX

        %i[string text].include?(self.class.columns_hash[column.to_s]&.type)
      end

      # Generate a tweak for encryption based on model and column
      def generate_tweak_for_column(column)
        # Use model and column name only - don't include record ID to ensure consistency
        # between encryption (before save) and decryption (after save)
        "#{self.class.name}:#{column}"
      end

      # Validate encryption key format and length
      def validate_encryption_key(key)
        return false unless key.is_a?(String)
        return false unless [16, 24, 32].include?(key.bytesize)
        
        true
      end

      # Handle errors during encryption/decryption
      def handle_encryption_error(error, column, operation)
        Rails.logger.error "FF1 #{operation} error for #{self.class.name}##{column}: #{error.message}" if defined?(Rails) && Rails.respond_to?(:logger)
        
        case operation
        when :encrypt
          # For encryption errors, we might want to fail fast
          raise FF1::Error, "Failed to encrypt #{column}: #{error.message}"
        when :decrypt
          # For decryption errors, we might want to return nil or the raw value
          # depending on application requirements
          Rails.logger.warn "Failed to decrypt #{column}, returning raw value" if defined?(Rails) && Rails.respond_to?(:logger)
          read_attribute(column)
        end
      end
    end
  end
end