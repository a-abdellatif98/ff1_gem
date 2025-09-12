# frozen_string_literal: true

require_relative 'active_record/base'
require_relative 'active_record/encryption'  
require_relative 'active_record/soft_delete'
require_relative 'active_record/scopes'

module FF1
  # ActiveRecord integration for FF1 Format Preserving Encryption
  #
  # Provides column-level encryption configuration, automatic encryption/decryption,
  # and GDPR-compliant soft delete functionality for Rails models.
  #
  # @example Usage
  #   class User < ApplicationRecord
  #     include FF1::ActiveRecord
  #     
  #     ff1_encrypt :email, :phone, mode: :reversible
  #     ff1_encrypt :ssn, mode: :irreversible  
  #   end
  #
  module ActiveRecord
    def self.included(base)
      base.extend ClassMethods
      base.include InstanceMethods
      base.include Base
      base.include Encryption
      base.include SoftDelete
      base.include Scopes
    end

    # Configuration for FF1 ActiveRecord integration
    class Configuration
      attr_accessor :global_key, :default_mode, :deleted_at_column, :ff1_deleted_column

      def initialize
        @global_key = nil
        @default_mode = FF1::Modes::REVERSIBLE
        @deleted_at_column = :deleted_at
        @ff1_deleted_column = :ff1_deleted
      end
    end

    # Global configuration accessor
    def self.configuration
      @configuration ||= Configuration.new
    end

    def self.configure
      yield(configuration)
    end

    module ClassMethods
      # Configure columns for FF1 encryption
      #
      # @param columns [Array<Symbol>] Column names to encrypt
      # @param mode [Symbol] Encryption mode (:reversible or :irreversible)
      # @param key [String] Encryption key (optional, uses global key if not provided)
      # @param radix [Integer] Radix for encryption (default: 10 for numeric, 256 for text)
      #
      def ff1_encrypt(*columns, mode: FF1::Modes::REVERSIBLE, key: nil, radix: nil)
        options = columns.extract_options!
        mode = options[:mode] || mode
        key = options[:key] || key
        radix = options[:radix] || radix

        columns.each do |column|
          ff1_encrypted_columns[column] = {
            mode: mode,
            key: key,
            radix: radix
          }
        end

        # Define getter and setter methods for encrypted columns
        columns.each do |column|
          define_encrypted_attribute_methods(column)
        end
      end

      # Get hash of encrypted columns and their configurations
      def ff1_encrypted_columns
        @ff1_encrypted_columns ||= {}
      end

      # Check if a column is encrypted
      def ff1_encrypted_column?(column)
        ff1_encrypted_columns.key?(column.to_sym)
      end

      private

      # Define attribute methods for encrypted columns
      def define_encrypted_attribute_methods(column)
        # Override the attribute reader
        define_method(column) do
          decrypt_attribute(column)
        end

        # Override the attribute writer
        define_method("#{column}=") do |value|
          set_encrypted_attribute(column, value)
        end
      end
    end

    module InstanceMethods
      # Get the encryption configuration for this model
      def ff1_config
        @ff1_config ||= self.class.ff1_encrypted_columns
      end

      # Check if this record has been soft deleted with FF1
      def ff1_deleted?
        deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
        respond_to?(deleted_at_column) &&
          !public_send(deleted_at_column).nil?
      end

      # Check if this record is active (not soft deleted)
      def ff1_active?
        !ff1_deleted?
      end
    end
  end
end