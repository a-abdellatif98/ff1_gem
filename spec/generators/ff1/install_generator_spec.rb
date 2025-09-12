# frozen_string_literal: true

require 'spec_helper'

begin
  require 'rails/generators'
  require 'generators/ff1/install_generator'
  require 'tempfile'
  require 'fileutils'
rescue LoadError => e
  puts "Skipping generator tests: #{e.message}"
  return
end

RSpec.describe FF1::Generators::InstallGenerator, type: :generator do
  include FileUtils

  let(:temp_dir) { Dir.mktmpdir }
  let(:destination_root) { temp_dir }

  before do
    # Setup Rails-like directory structure
    mkdir_p File.join(temp_dir, 'config', 'initializers')
    mkdir_p File.join(temp_dir, 'db', 'migrate')
    mkdir_p File.join(temp_dir, 'app', 'models')

    # Mock Rails environment
    allow(Rails).to receive(:root).and_return(Pathname.new(temp_dir))
    
    # Change to temp directory for generator
    @original_dir = Dir.pwd
    Dir.chdir(temp_dir)
  end

  after do
    Dir.chdir(@original_dir)
    FileUtils.rm_rf(temp_dir)
  end

  describe 'initializer generation' do
    it 'generates initializer when no models specified' do
      generator = described_class.new([])
      
      expect { generator.generate_migration }.not_to raise_error
      
      initializer_path = File.join('config', 'initializers', 'ff1.rb')
      expect(File.exist?(initializer_path)).to be true
      
      content = File.read(initializer_path)
      expect(content).to include('FF1::ActiveRecord.configure')
      expect(content).to include('config.global_key')
      expect(content).to include('SecureRandom.bytes(32)')
    end
  end

  describe 'model migration generation' do
    before do
      # Create a mock User model
      user_model = <<~RUBY
        class User < ApplicationRecord
          include FF1::ActiveRecord
          ff1_encrypt :email, :phone
        end
      RUBY
      
      File.write(File.join('app', 'models', 'user.rb'), user_model)
      
      # Mock the User class
      stub_const('User', Class.new)
    end

    it 'generates migration for specified model' do
      generator = described_class.new(['User'])
      
      expect { generator.generate_migration }.not_to raise_error
      
      # Check migration file was created
      migration_files = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_users.rb'))
      expect(migration_files).not_to be_empty
      
      migration_content = File.read(migration_files.first)
      expect(migration_content).to include('add_column :users, :deleted_at, :datetime')
      expect(migration_content).to include('add_column :users, :ff1_deleted, :boolean')
      expect(migration_content).to include('add_index :users, :deleted_at')
      expect(migration_content).to include('add_index :users, :ff1_deleted')
    end

    it 'generates migrations for multiple models' do
      generator = described_class.new(['User', 'Post'])
      
      expect { generator.generate_migration }.not_to raise_error
      
      user_migration = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_users.rb'))
      post_migration = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_posts.rb'))
      
      expect(user_migration).not_to be_empty
      expect(post_migration).not_to be_empty
    end

    it 'respects custom column names' do
      generator = described_class.new(
        ['User'],
        deleted_at_column: 'removed_at',
        ff1_deleted_column: 'is_encrypted'
      )
      
      expect { generator.generate_migration }.not_to raise_error
      
      migration_files = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_users.rb'))
      migration_content = File.read(migration_files.first)
      
      expect(migration_content).to include('add_column :users, :removed_at, :datetime')
      expect(migration_content).to include('add_column :users, :is_encrypted, :boolean')
    end

    it 'can skip indexes when requested' do
      generator = described_class.new(['User'], add_indexes: false)
      
      expect { generator.generate_migration }.not_to raise_error
      
      migration_files = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_users.rb'))
      migration_content = File.read(migration_files.first)
      
      expect(migration_content).not_to include('add_index')
    end

    it 'handles non-existent models gracefully' do
      generator = described_class.new(['NonExistentModel'])
      
      expect { generator.generate_migration }.not_to raise_error
      
      migration_files = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_non_existent_models.rb'))
      expect(migration_files).not_to be_empty
    end
  end

  describe 'migration template' do
    it 'generates valid ActiveRecord migration' do
      generator = described_class.new(['TestModel'])
      generator.generate_migration
      
      migration_files = Dir.glob(File.join('db', 'migrate', '*_add_ff1_columns_to_test_models.rb'))
      migration_content = File.read(migration_files.first)
      
      # Should be valid Ruby code
      expect { eval(migration_content) }.not_to raise_error
      
      # Should include proper migration structure
      expect(migration_content).to include('class AddFf1ColumnsToTestModels < ActiveRecord::Migration')
      expect(migration_content).to include('def change')
    end

    it 'includes proper timestamp in filename' do
      generator = described_class.new(['User'])
      
      # Mock timestamp
      allow(Time).to receive(:current).and_return(Time.parse('2023-01-01 12:00:00'))
      
      generator.generate_migration
      
      migration_files = Dir.glob(File.join('db', 'migrate', '20230101120000_add_ff1_columns_to_users.rb'))
      expect(migration_files).not_to be_empty
    end
  end

  describe 'initializer template' do
    it 'includes comprehensive configuration examples' do
      generator = described_class.new([])
      generator.generate_migration
      
      initializer_content = File.read(File.join('config', 'initializers', 'ff1.rb'))
      
      expect(initializer_content).to include('Rails.application.credentials.ff1_encryption_key')
      expect(initializer_content).to include("ENV['FF1_ENCRYPTION_KEY']")
      expect(initializer_content).to include('config.default_mode = FF1::Modes::REVERSIBLE')
      expect(initializer_content).to include('config.deleted_at_column = :deleted_at')
      expect(initializer_content).to include('config.ff1_deleted_column = :ff1_deleted')
      
      # Should include usage examples
      expect(initializer_content).to include('class User < ApplicationRecord')
      expect(initializer_content).to include('include FF1::ActiveRecord')
      expect(initializer_content).to include('ff1_encrypt :email, :phone')
      expect(initializer_content).to include('user.destroy     # Soft deletes')
      expect(initializer_content).to include('User.ff1_active')
    end
  end
end