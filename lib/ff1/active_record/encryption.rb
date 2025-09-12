# frozen_string_literal: true

module FF1
  module ActiveRecord
    # Handles automatic encryption and decryption of configured columns
    module Encryption
      extend ActiveSupport::Concern if defined?(ActiveSupport::Concern)

      included do
        # Hook into ActiveRecord callbacks
        before_save :encrypt_ff1_columns
        after_initialize :setup_ff1_attributes
        after_find :setup_ff1_attributes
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

      # Decrypt an attribute value
      def decrypt_attribute(column)
        return nil unless ff1_config.key?(column.to_sym)

        # Return cached decrypted value if available
        decrypted_var = "@ff1_decrypted_#{column}"
        return instance_variable_get(decrypted_var) if instance_variable_defined?(decrypted_var)

        encrypted_value = read_attribute(column)
        return nil if encrypted_value.nil? || encrypted_value == ''

        config = ff1_config[column.to_sym]
        
        # If in irreversible mode, we can't decrypt
        if config[:mode] == FF1::Modes::IRREVERSIBLE
          # Return a placeholder or the encrypted value itself
          return "[ENCRYPTED]"
        end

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
          handle_encryption_error(e, column, :decrypt)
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
        return nil if value.nil? || value == ''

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

      # Check if an encrypted attribute has changed
      def ff1_attribute_changed?(attr_name)
        if ff1_config.key?(attr_name.to_sym)
          # Check if decrypted value has changed
          decrypted_var = "@ff1_decrypted_#{attr_name}"
          current_decrypted = instance_variable_get(decrypted_var) if instance_variable_defined?(decrypted_var)
          
          # Get original encrypted value
          original_encrypted = attribute_was(attr_name)
          
          # If we have no original value, this is a new record or new attribute
          return true if original_encrypted.nil?

          # Try to decrypt original value for comparison
          begin
            config = ff1_config[attr_name.to_sym]
            return true if config[:mode] == FF1::Modes::IRREVERSIBLE
            
            cipher = get_cipher_for_column(attr_name, FF1::Modes::REVERSIBLE)
            tweak = generate_tweak_for_column(attr_name)
            
            original_decrypted = if text_column?(attr_name)
                                   cipher.decrypt_text(original_encrypted, tweak)
                                 else
                                   cipher.decrypt(original_encrypted, tweak)
                                 end
            
            current_decrypted != original_decrypted
          rescue FF1::Error
            # If we can't decrypt, assume it has changed
            true
          end
        else
          false
        end
      end
    end
  end
end