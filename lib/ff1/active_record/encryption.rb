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
          instance_variable_defined?(decrypted_var) || ff1_read_value_changed?(attr_name)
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
          elsif ff1_read_value_changed?(column)
            # A string returned by a read and then changed in place (email << '.uk')
            encrypted_value = encrypt_attribute_value(column, instance_variable_get("@ff1_read_#{column}"), config[:mode])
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

      # Clear pending writes and read caches after save
      def clear_ff1_decrypted_cache
        ff1_config.each_key do |column|
          ["@ff1_decrypted_#{column}", "@ff1_read_#{column}", "@ff1_read_original_#{column}"].each do |var|
            remove_instance_variable(var) if instance_variable_defined?(var)
          end
        end
      end

      # Decrypt an attribute value
      def decrypt_attribute(column)
        return nil unless ff1_config.key?(column.to_sym)

        config = ff1_config[column.to_sym]
        # A pending write (@ff1_decrypted_) is encrypted on save; a read (@ff1_read_) never is
        pending_var = "@ff1_decrypted_#{column}"
        read_var = "@ff1_read_#{column}"
        # One-way columns and soft-deleted records cannot be decrypted, so readers get a placeholder
        return '[ENCRYPTED]' if FF1::Modes.one_way?(config[:mode]) || ff1_deleted?

        return instance_variable_get(pending_var) if instance_variable_defined?(pending_var)
        return instance_variable_get(read_var) if instance_variable_defined?(read_var)

        encrypted_value = read_attribute(column)
        return nil if encrypted_value.nil?
        return '' if encrypted_value == ''

        begin
          cipher = get_cipher_for_column(column, FF1::Modes::REVERSIBLE)
          tweak = generate_tweak_for_column(column)
          
          decrypted_value = if ff1_text_mode?(column)
                              cipher.decrypt_text(encrypted_value, tweak)
                            else
                              cipher.decrypt(encrypted_value, tweak)
                            end

          instance_variable_set("@ff1_read_original_#{column}", decrypted_value.dup.freeze)
          instance_variable_set(read_var, decrypted_value)
        rescue FF1::Error
          # Values that cannot be decrypted (one-way, or written by ff1 1.x) read as a placeholder
          '[ENCRYPTED]'
        end
      end

      # Set an encrypted attribute value (stores for later encryption)
      def set_encrypted_attribute(column, value)
        decrypted_var = "@ff1_decrypted_#{column}"
        ["@ff1_read_#{column}", "@ff1_read_original_#{column}"].each do |var|
          remove_instance_variable(var) if instance_variable_defined?(var)
        end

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

      # True when a value returned by a read no longer equals what was decrypted
      def ff1_read_value_changed?(column)
        read_var = "@ff1_read_#{column}"
        original_var = "@ff1_read_original_#{column}"
        return false unless instance_variable_defined?(read_var) && instance_variable_defined?(original_var)

        instance_variable_get(read_var) != instance_variable_get(original_var)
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

          if ff1_text_mode?(column)
            cipher.encrypt_text(value.to_s, tweak)
          else
            cipher.encrypt(value.to_s, tweak)
          end
        rescue FF1::Error => e
          handle_encryption_error(e, column, :encrypt)
        end
      end

    end
  end
end