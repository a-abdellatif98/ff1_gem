# frozen_string_literal: true

module FF1
  module ActiveRecord
    # GDPR-compliant soft delete with irreversible encryption
    module SoftDelete
      extend ActiveSupport::Concern if defined?(ActiveSupport::Concern)

      included do
        # Override destroy to perform soft delete with encryption
        alias_method :hard_destroy, :destroy
      end

      # Soft delete with irreversible encryption for GDPR compliance
      #
      # Instead of actually deleting the record, this method:
      # 1. Encrypts all configured columns with irreversible encryption
      # 2. Sets deleted_at timestamp
      # 3. Sets ff1_deleted flag to true
      # 4. Saves the record with encrypted sensitive data
      #
      # This ensures compliance with GDPR "right to be forgotten" while
      # maintaining referential integrity and audit trails.
      #
      def destroy
        return hard_destroy unless should_ff1_soft_delete?

        run_callbacks :destroy do
          ff1_soft_delete
        end
      end

      # Perform the actual soft delete with irreversible encryption
      def ff1_soft_delete
        return false if ff1_deleted?

        transaction do
          # First, irreversibly encrypt all configured columns
          irreversibly_encrypt_all_columns

          # Set deletion metadata
          deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
          ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column

          if respond_to?("#{deleted_at_column}=")
            public_send("#{deleted_at_column}=", Time.current)
          end

          if respond_to?("#{ff1_deleted_column}=")
            public_send("#{ff1_deleted_column}=", true)
          end

          # Save with validation skips to ensure deletion succeeds
          save!(validate: false)

          # Clear any cached decrypted values
          clear_ff1_decrypted_cache

          # Freeze the object to prevent further modifications
          freeze
        end

        true
      rescue => e
        Rails.logger.error "FF1 soft delete failed for #{self.class.name}##{id}: #{e.message}" if defined?(Rails) && Rails.respond_to?(:logger)
        false
      end

      # Restore a soft-deleted record (if possible)
      #
      # Note: This only restores the deletion flags and timestamp.
      # The irreversibly encrypted data cannot be recovered.
      #
      def ff1_restore
        return false unless ff1_deleted?

        # If object is frozen (after soft delete), we need to reload it first
        reload if frozen?

        transaction do
          deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
          ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column

          if respond_to?("#{deleted_at_column}=")
            public_send("#{deleted_at_column}=", nil)
          end

          if respond_to?("#{ff1_deleted_column}=")
            public_send("#{ff1_deleted_column}=", false)
          end

          save!(validate: false)
        end

        true
      rescue => e
        Rails.logger.error "FF1 restore failed for #{self.class.name}##{id}: #{e.message}" if defined?(Rails) && Rails.respond_to?(:logger)
        false
      end

      # Check if record should be truly destroyed (hard delete)
      def ff1_hard_destroy!
        # Call the original ActiveRecord destroy method directly
        # We need to bypass our soft delete logic completely
        
        run_callbacks :destroy do
          # Directly delete from database without soft delete logic
          self.class.delete(id)
        end
        
        # Freeze the object as per normal ActiveRecord destroy behavior
        freeze
      end

      # Get the timestamp when the record was soft deleted
      def ff1_deleted_at
        deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
        respond_to?(deleted_at_column) ? public_send(deleted_at_column) : nil
      end

      private

      # Determine if this record should use FF1 soft delete
      def should_ff1_soft_delete?
        # Only soft delete if:
        # 1. Model has encrypted columns configured
        # 2. Model has the required deletion tracking columns
        return false if ff1_config.empty?

        deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
        ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column

        respond_to?("#{deleted_at_column}=") && respond_to?("#{ff1_deleted_column}=")
      end

      # Irreversibly encrypt all configured columns
      def irreversibly_encrypt_all_columns
        ff1_config.each do |column, _config|
          current_value = read_attribute(column)
          next if current_value.nil? || current_value == ''

          # Always use irreversible mode for soft delete
          encrypted_value = encrypt_attribute_value(column, current_value, FF1::Modes::IRREVERSIBLE)
          write_attribute(column, encrypted_value) if encrypted_value

          Rails.logger.info "FF1 irreversibly encrypted #{self.class.name}##{column} during soft delete" if defined?(Rails) && Rails.respond_to?(:logger)
        end
      end

      # Clear cached decrypted values
      def clear_ff1_decrypted_cache
        ff1_config.keys.each do |column|
          decrypted_var = "@ff1_decrypted_#{column}"
          remove_instance_variable(decrypted_var) if instance_variable_defined?(decrypted_var)
        end
      end

      module ClassMethods
        # Bulk soft delete with irreversible encryption
        #
        # @param conditions [Hash] Conditions for records to soft delete
        # @return [Integer] Number of records soft deleted
        #
        def ff1_destroy_all(conditions = {})
          records = where(conditions).ff1_active
          count = 0

          records.find_each do |record|
            count += 1 if record.destroy
          end

          count
        end

        # Permanently remove soft-deleted records from database
        #
        # @param older_than [ActiveSupport::Duration] Only purge records deleted longer ago than this
        # @return [Integer] Number of records permanently deleted
        #
        def ff1_purge_deleted(older_than: 30.days)
          deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
          
          conditions = {}
          conditions[FF1::ActiveRecord.configuration.ff1_deleted_column] = true
          conditions[deleted_at_column] = ...older_than.ago if older_than

          where(conditions).delete_all
        end
      end
    end
  end
end