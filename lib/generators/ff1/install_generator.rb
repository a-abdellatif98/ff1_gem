# frozen_string_literal: true

module Ff1
  module Generators
    # Rails generator for FF1 ActiveRecord integration
    #
    # Generates migration to add required columns for FF1 soft delete functionality
    #
    # Usage:
    #   rails generate ff1:install
    #   rails generate ff1:install User
    #   rails generate ff1:install User Post Comment
    #
    class InstallGenerator < Rails::Generators::Base
      include Rails::Generators::Migration
      include Rails::Generators::Actions
      source_root File.expand_path('templates', __dir__)

      argument :models, type: :array, default: [], banner: "model1 model2"
      
      class_option :deleted_at_column, type: :string, default: 'deleted_at',
                   desc: 'Name of the deleted_at timestamp column'
      
      class_option :ff1_deleted_column, type: :string, default: 'ff1_deleted',
                   desc: 'Name of the FF1 deleted boolean column'
      
      class_option :add_indexes, type: :boolean, default: true,
                   desc: 'Add database indexes for performance'

      # Required for Rails::Generators::Migration
      def self.next_migration_number(path)
        Time.now.strftime("%Y%m%d%H%M%S")
      end

      def generate_migration
        if models.empty?
          say "Generating FF1 configuration initializer..."
          generate_initializer
        else
          models.each do |model_name|
            generate_model_migration(model_name)
          end
        end
      end

      private

      def generate_initializer
        template 'initializer.rb', 'config/initializers/ff1.rb'
        say "FF1 initializer created at config/initializers/ff1.rb", :green
        say ""
        say "Next steps:", :blue
        say "1. Set your encryption key in the initializer"
        say "2. Run: rails generate ff1:install ModelName for each model you want to enable"
        say "3. Run: rails db:migrate"
      end

      def generate_model_migration(model_name)
        model_class_name = model_name.camelize
        table_name = model_name.underscore.pluralize
        migration_name = "add_ff1_columns_to_#{table_name}"
        migration_class_name = "AddFf1ColumnsTo#{model_class_name.pluralize}"

        # Check if model exists
        begin
          model_class_name.constantize
        rescue NameError
          say "Warning: Model #{model_class_name} not found. Creating migration anyway.", :yellow
        end

        # Generate migration file
        migration_template 'migration.rb.erb',
                          "db/migrate/#{timestamp}_#{migration_name}.rb",
                          migration_class: migration_class_name,
                          table_name: table_name,
                          deleted_at_column: deleted_at_column,
                          ff1_deleted_column: ff1_deleted_column,
                          add_indexes: add_indexes?

        say "Migration created for #{model_class_name}", :green
        say "Run 'rails db:migrate' to apply the changes", :blue
      end

      def timestamp
        Time.now.strftime("%Y%m%d%H%M%S")
      end

      def deleted_at_column
        options['deleted_at_column']
      end

      def ff1_deleted_column
        options['ff1_deleted_column']
      end

      def add_indexes?
        options['add_indexes']
      end
    end
  end
end