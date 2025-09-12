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

        cache_key = "#{self.class.name}:#{column}:#{mode}:#{key.hash}:#{radix}"

        Base::CIPHER_CACHE[cache_key] ||= FF1::Cipher.new(key, radix, mode)
      end

      # Determine appropriate radix for a column based on its type
      def determine_radix_for_column(column)
        column_type = self.class.columns_hash[column.to_s]&.type
        
        case column_type
        when :integer, :bigint, :decimal
          10  # Numeric columns use base 10
        when :string, :text
          256 # Text columns use base 256 for full UTF-8 support
        else
          256 # Default to text mode for unknown types
        end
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