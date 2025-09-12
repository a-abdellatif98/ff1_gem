# frozen_string_literal: true

module FF1
  module ActiveRecord
    # Query scopes for FF1-enabled models
    module Scopes
      extend ActiveSupport::Concern if defined?(ActiveSupport::Concern)

      included do
        # Define scopes for querying active vs soft-deleted records
        
        # Scope for active (not soft-deleted) records
        scope :ff1_active, -> do
          ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column
          
          if column_names.include?(ff1_deleted_column.to_s)
            where(ff1_deleted_column => [nil, false])
          else
            all
          end
        end

        # Scope for soft-deleted records
        scope :ff1_deleted, -> do
          ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column
          
          if column_names.include?(ff1_deleted_column.to_s)
            where(ff1_deleted_column => true)
          else
            none
          end
        end

        # Scope for all records (active + soft-deleted)
        scope :ff1_all, -> { unscoped }

        # Scope for recently deleted records
        scope :ff1_recently_deleted, ->(within: 7.days) do
          deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
          ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column
          
          if column_names.include?(deleted_at_column.to_s) && column_names.include?(ff1_deleted_column.to_s)
            where(ff1_deleted_column => true)
              .where(deleted_at_column => within.ago..Time.current)
          else
            none
          end
        end

        # Scope for old deleted records (candidates for purging)
        scope :ff1_old_deleted, ->(older_than: 30.days) do
          deleted_at_column = FF1::ActiveRecord.configuration.deleted_at_column
          ff1_deleted_column = FF1::ActiveRecord.configuration.ff1_deleted_column
          
          if column_names.include?(deleted_at_column.to_s) && column_names.include?(ff1_deleted_column.to_s)
            where(ff1_deleted_column => true)
              .where("#{deleted_at_column} < ?", older_than.ago)
          else
            none
          end
        end

# Note: default_scope commented out as it can interfere with tests and normal queries
        # To enable default hiding of deleted records, uncomment the lines below:
        # 
        # default_scope -> do
        #   if FF1::ActiveRecord.configuration.respond_to?(:hide_deleted_by_default) &&
        #      FF1::ActiveRecord.configuration.hide_deleted_by_default == false
        #     all
        #   else
        #     ff1_active
        #   end
        # end
      end

      module ClassMethods
        # Count active records
        def ff1_active_count
          ff1_active.count
        end

        # Count soft-deleted records
        def ff1_deleted_count
          ff1_deleted.count
        end

        # Find including soft-deleted records
        def ff1_find(id)
          ff1_all.find(id)
        end

        # Find active record by ID
        def ff1_find_active(id)
          ff1_active.find(id)
        end

        # Find soft-deleted record by ID
        def ff1_find_deleted(id)
          ff1_deleted.find(id)
        end

        # Statistics about FF1 usage in this model
        def ff1_stats
          {
            total_records: ff1_all.count,
            active_records: ff1_active_count,
            deleted_records: ff1_deleted_count,
            encrypted_columns: ff1_encrypted_columns.keys,
            deletion_rate: ff1_all.count > 0 ? (ff1_deleted_count.to_f / ff1_all.count * 100).round(2) : 0
          }
        end

        # Batch process records with FF1 encryption
        #
        # @param batch_size [Integer] Number of records to process at once
        # @param scope [Symbol] Scope to use (:active, :deleted, :all)
        # @yield [record] Block to execute for each record
        #
        def ff1_find_each(batch_size: 1000, scope: :active)
          target_scope = case scope
                         when :active then ff1_active
                         when :deleted then ff1_deleted
                         when :all then ff1_all
                         else ff1_active
                         end

          target_scope.find_each(batch_size: batch_size) do |record|
            yield(record)
          end
        end

        # Batch encrypt existing data in database
        #
        # This method is useful for migrating existing data to use FF1 encryption.
        # It processes records in batches to avoid memory issues.
        #
        # @param columns [Array<Symbol>] Columns to encrypt (nil for all configured columns)
        # @param batch_size [Integer] Number of records to process at once
        # @param mode [Symbol] Encryption mode to use
        #
        def ff1_encrypt_existing_data!(columns: nil, batch_size: 100, mode: FF1::Modes::REVERSIBLE)
          columns ||= ff1_encrypted_columns.keys
          processed = 0
          errors = 0

          transaction do
            ff1_active.find_each(batch_size: batch_size) do |record|
              begin
                columns.each do |column|
                  current_value = record.read_attribute(column)
                  next if current_value.nil? || current_value == ''

                  # Only encrypt if not already encrypted (basic heuristic)
                  next if already_encrypted?(current_value, column)

                  encrypted_value = record.encrypt_attribute_value(column, current_value, mode)
                  record.write_attribute(column, encrypted_value) if encrypted_value
                end

                record.save!(validate: false)
                processed += 1
              rescue => e
                Rails.logger.error "Failed to encrypt #{name}##{record.id}: #{e.message}" if defined?(Rails) && Rails.respond_to?(:logger)
                errors += 1
              end
            end
          end

          Rails.logger.info "FF1 batch encryption complete: #{processed} processed, #{errors} errors" if defined?(Rails) && Rails.respond_to?(:logger)
          { processed: processed, errors: errors }
        end

        private

        # Basic heuristic to check if a value is already encrypted
        def already_encrypted?(value, column)
          return false unless value.is_a?(String)

          # For text columns, check if it looks like base64
          if text_column_type?(column) && value.match?(/\A[A-Za-z0-9+\/]+=*\z/) && value.length > 10
            return true
          end

          # For numeric columns, check if it has the expected format
          if numeric_column_type?(column) && value.match?(/\A\d+\z/) && value.length >= 2
            # This is a weak heuristic - in practice you might want to maintain
            # a migration flag or check against known unencrypted patterns
            false
          else
            false
          end
        end

        def text_column_type?(column)
          column_type = columns_hash[column.to_s]&.type
          [:string, :text].include?(column_type)
        end

        def numeric_column_type?(column)
          column_type = columns_hash[column.to_s]&.type
          [:integer, :bigint, :decimal].include?(column_type)
        end
      end
    end
  end
end