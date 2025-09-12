# frozen_string_literal: true

module FF1
  module ActiveRecord
    # Handles automatic encryption and decryption of configured columns
    module Encryption
      extend ActiveSupport::Concern if defined?(ActiveSupport::Concern)

      included do
        # Hook into ActiveRecord callbacks
        before_save :encrypt_ff1_columns
        after_save :clear_ff1_decrypted_cache
        after_initialize :setup_ff1_attributes
        after_find :setup_ff1_attributes
      end

      # Check if an encrypted attribute has changed
      def ff1_attribute_changed?(attr_name)
        if ff1_config.key?(attr_name.to_sym)
          # Check if we have a pending decrypted value (indicating a change)
          decrypted_var = "@ff1_decrypted_#{attr_name}"
          instance_variable_defined?(decrypted_var)
        else
          false
        end
      end

      private

      # Encrypt all configured FF1 columns before saving
      def encrypt_ff1_columns
        return unless respond_to?(:ff1_config) && ff1_config
        
        ff1_config.each do |column, config|
          # Check if this attribute needs encryption
          decrypted_var = "@ff1_decrypted_#{column}"
          has_decrypted_value = instance_variable_defined?(decrypted_var)
          decrypted_value = instance_variable_get(decrypted_var) if has_decrypted_value
          
          # Only encrypt if we have a decrypted value set or this is a new record with a value
          if has_decrypted_value && !decrypted_value.nil?
            encrypted_value = encrypt_attribute_value(column, decrypted_value, config[:mode])
            write_attribute(column, encrypted_value) if encrypted_value
          elsif new_record?
            raw_value = read_attribute(column)
            if raw_value && !raw_value.empty?
              encrypted_value = encrypt_attribute_value(column, raw_value, config[:mode])
              write_attribute(column, encrypted_value) if encrypted_value
            end
          end
        end
      end

      # Setup decrypted attribute values after initialization
      def setup_ff1_attributes
        return unless persisted?

        ff1_config.each do |column, _config|
          # Store the encrypted value separately so we can access decrypted values
          encrypted_value = read_attribute(column)
          instance_variable_set("@ff1_encrypted_#{column}", encrypted_value)
        end
      end

      # Clear cached decrypted values after save
      def clear_ff1_decrypted_cache
        ff1_config.keys.each do |column|
          decrypted_var = "@ff1_decrypted_#{column}"
          remove_instance_variable(decrypted_var) if instance_variable_defined?(decrypted_var)
        end
      end

      # Decrypt an attribute value
      def decrypt_attribute(column)
        return nil unless ff1_config.key?(column.to_sym)

        config = ff1_config[column.to_sym]
        decrypted_var = "@ff1_decrypted_#{column}"
        
        # If in irreversible mode, always return placeholder
        if config[:mode] == FF1::Modes::IRREVERSIBLE
          instance_variable_set(decrypted_var, "[ENCRYPTED]")
          return "[ENCRYPTED]"
        end

        # If record is soft-deleted, all data should be treated as irreversible
        if ff1_deleted?
          instance_variable_set(decrypted_var, "[ENCRYPTED]")
          return "[ENCRYPTED]"
        end

        # Return cached decrypted value if available (only for reversible columns)
        return instance_variable_get(decrypted_var) if instance_variable_defined?(decrypted_var)

        encrypted_value = read_attribute(column)
        return nil if encrypted_value.nil?
        return '' if encrypted_value == ''

        begin
          cipher = get_cipher_for_column(column, FF1::Modes::REVERSIBLE)
          tweak = generate_tweak_for_column(column)
          
          decrypted_value = if text_column?(column)
                              cipher.decrypt_text(encrypted_value, tweak)
                            else
                              cipher.decrypt(encrypted_value, tweak)
                            end

          # Cache the decrypted value
          instance_variable_set(decrypted_var, decrypted_value)
          decrypted_value
        rescue FF1::Error => e
          # If decryption fails (possibly due to irreversible encryption), return placeholder
          instance_variable_set(decrypted_var, "[ENCRYPTED]")
          "[ENCRYPTED]"
        end
      end

      # Set an encrypted attribute value (stores for later encryption)
      def set_encrypted_attribute(column, value)
        # Clear any existing cached decrypted value
        decrypted_var = "@ff1_decrypted_#{column}"
        remove_instance_variable(decrypted_var) if instance_variable_defined?(decrypted_var)

        if value.nil?
          # Handle nil values
          instance_variable_set(decrypted_var, nil)
          write_attribute(column, nil)
        else
          # Store the plaintext value for immediate access and later encryption
          instance_variable_set(decrypted_var, value)
          
          # Mark the attribute as changed so ActiveRecord knows to save it
          attribute_will_change!(column.to_s) if respond_to?(:attribute_will_change!)
        end
      end

      # Encrypt a single attribute value
      def encrypt_attribute_value(column, value, mode = nil)
        return nil if value.nil?
        return '' if value == ''

        config = ff1_config[column.to_sym]
        mode ||= config[:mode]

        begin
          cipher = get_cipher_for_column(column, mode)
          tweak = generate_tweak_for_column(column)

          if text_column?(column)
            cipher.encrypt_text(value.to_s, tweak)
          else
            cipher.encrypt(value.to_s, tweak)
          end
        rescue FF1::Error => e
          handle_encryption_error(e, column, :encrypt)
        end
      end

      # Check if a column is a text-based column
      def text_column?(column)
        column_type = self.class.columns_hash[column.to_s]&.type
        [:string, :text].include?(column_type)
      end
    end
  end
end