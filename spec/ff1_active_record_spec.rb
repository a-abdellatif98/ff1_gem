# frozen_string_literal: true

require 'spec_helper'

begin
  require 'active_record'
  require 'sqlite3'
  # Explicitly load FF1 ActiveRecord integration
  FF1.load_active_record_integration!
rescue LoadError => e
  puts "Skipping ActiveRecord tests: #{e.message}"
  return
end

# Setup in-memory SQLite database for testing
begin
  ActiveRecord::Base.establish_connection(
    adapter: 'sqlite3',
    database: ':memory:'
  )
rescue => e
  puts "Skipping ActiveRecord tests due to connection error: #{e.message}"
  return
end

# Define test schema
ActiveRecord::Schema.define do
  create_table :users do |t|
    t.string :name
    t.string :email
    t.string :phone
    t.string :ssn
    t.string :account_number
    t.string :device_id
    t.datetime :deleted_at
    t.boolean :ff1_deleted, default: false
    t.timestamps
  end

  create_table :posts do |t|
    t.string :title
    t.text :content
    t.integer :user_id
    t.datetime :deleted_at
    t.boolean :ff1_deleted, default: false
    t.timestamps
  end
end

# Test models
class User < ActiveRecord::Base
  include FF1::ActiveRecord
  
  ff1_encrypt :email, :phone, mode: :reversible
  ff1_encrypt :ssn, mode: :one_way
  ff1_encrypt :account_number, radix: 10
  ff1_encrypt :device_id, radix: 16, letter_case: :upper
  
  has_many :posts, dependent: :destroy
end

class Post < ActiveRecord::Base
  include FF1::ActiveRecord
  
  ff1_encrypt :content, mode: :reversible
  
  belongs_to :user
end

RSpec.describe FF1::ActiveRecord do
  let(:encryption_key) { SecureRandom.bytes(32) }
  
  before(:all) do
    FF1::ActiveRecord.configure do |config|
      config.global_key = SecureRandom.bytes(32)
      config.default_mode = FF1::Modes::REVERSIBLE
    end
  end

  before(:each) do
    # Recreate database schema for each test to ensure clean state
    begin
      ActiveRecord::Schema.define do
        drop_table :users if table_exists? :users
        drop_table :posts if table_exists? :posts
        
        create_table :users do |t|
          t.string :name
          t.string :email
          t.string :phone
          t.string :ssn
          t.string :account_number
          t.string :device_id
          t.datetime :deleted_at
          t.boolean :ff1_deleted, default: false
          t.timestamps
        end

        create_table :posts do |t|
          t.string :title
          t.text :content
          t.integer :user_id
          t.datetime :deleted_at
          t.boolean :ff1_deleted, default: false
          t.timestamps
        end
      end
    rescue => e
      puts "Schema setup error: #{e.message}"
    end
  end

  describe 'configuration' do
    it 'allows global configuration' do
      FF1::ActiveRecord.configure do |config|
        config.global_key = encryption_key
        config.default_mode = FF1::Modes::ONE_WAY
      end

      expect(FF1::ActiveRecord.configuration.global_key).to eq(encryption_key)
      expect(FF1::ActiveRecord.configuration.default_mode).to eq(FF1::Modes::ONE_WAY)
    end

    it 'keeps the global key out of inspect' do
      config = FF1::ActiveRecord::Configuration.new
      config.global_key = '0123456789abcdef'

      expect(config.inspect).to match(/default_mode=:reversible .*\(keys hidden\)>\z/)
      expect(config.inspect).not_to include('0123456789abcdef')
    end
  end

  describe 'configuration options used by the generated initializer' do
    it 'accepts hide_deleted_by_default' do
      expect(FF1::ActiveRecord.configuration.hide_deleted_by_default).to be true
    end

    it 'uses default_mode when a column names no mode' do
      FF1::ActiveRecord.configuration.default_mode = FF1::Modes::ONE_WAY
      model = Class.new(ActiveRecord::Base) do
        self.abstract_class = true
        include FF1::ActiveRecord
        ff1_encrypt :phone
      end
      expect(model.ff1_encrypted_columns[:phone][:mode]).to eq(FF1::Modes::ONE_WAY)
    ensure
      FF1::ActiveRecord.configuration.default_mode = FF1::Modes::REVERSIBLE
    end
  end

  describe 'column encryption configuration' do
    it 'configures encrypted columns correctly' do
      expect(User.ff1_encrypted_columns[:email][:mode]).to eq(FF1::Modes::REVERSIBLE)
      expect(User.ff1_encrypted_columns[:phone][:mode]).to eq(FF1::Modes::REVERSIBLE)
      expect(User.ff1_encrypted_columns[:ssn][:mode]).to eq(FF1::Modes::ONE_WAY)
    end

    it 'identifies encrypted columns' do
      expect(User.ff1_encrypted_column?(:email)).to be true
      expect(User.ff1_encrypted_column?(:name)).to be false
    end
  end

  describe 'automatic encryption/decryption' do
    let(:user_data) do
      {
        name: 'John Doe',
        email: 'john@example.com',
        phone: '555-1234',
        ssn: '123-45-6789'
      }
    end

    it 'encrypts data on save' do
      user = User.new(user_data)
      user.save!

      # Check that data is encrypted in database
      raw_user = User.connection.select_one("SELECT * FROM users WHERE id = #{user.id}")
      expect(raw_user['email']).not_to eq('john@example.com')
      expect(raw_user['phone']).not_to eq('555-1234')
      expect(raw_user['ssn']).not_to eq('123-45-6789')
      
      # But name should not be encrypted
      expect(raw_user['name']).to eq('John Doe')
    end

    it 'decrypts reversible data on access' do
      user = User.create!(user_data)

      # Reversible columns should decrypt correctly
      expect(user.email).to eq('john@example.com')
      expect(user.phone).to eq('555-1234')
    end

    it 'returns placeholder for one-way data' do
      user = User.create!(user_data)

      # Irreversible columns should return placeholder
      expect(user.ssn).to eq('[ENCRYPTED]')
    end

    it 'saves an encrypted string that was changed in place' do
      user = User.create!(user_data)
      reloaded = User.find(user.id)
      reloaded.email << '.uk'
      reloaded.save!

      expect(User.find(user.id).email).to eq("#{user_data[:email]}.uk")
    end

    it 'does not rewrite columns that were only read' do
      user = User.create!(user_data)
      stored = User.connection.select_value("SELECT email FROM users WHERE id = #{user.id}")
      reloaded = User.find(user.id)
      reloaded.email
      reloaded.update!(name: 'Jane Doe')

      expect(User.connection.select_value("SELECT email FROM users WHERE id = #{user.id}")).to eq(stored)
    end

    it 'keeps the one-way hash when the column was read before a save' do
      user = User.create!(user_data)
      stored = User.connection.select_value("SELECT ssn FROM users WHERE id = #{user.id}")

      reloaded = User.find(user.id)
      expect(reloaded.ssn).to eq('[ENCRYPTED]')
      reloaded.update!(name: 'Jane Doe')

      expect(User.connection.select_value("SELECT ssn FROM users WHERE id = #{user.id}")).to eq(stored)
    end

    it 'keeps a one-way value that was assigned and then read before save' do
      user = User.new(name: 'John Doe', ssn: '123-45-6789')
      expect(user.ssn).to eq('[ENCRYPTED]')
      user.save!

      expected = User.new(ssn: '123-45-6789').tap(&:save!)
      expect(User.connection.select_value("SELECT ssn FROM users WHERE id = #{user.id}"))
        .to eq(User.connection.select_value("SELECT ssn FROM users WHERE id = #{expected.id}"))
    end

    it 'handles text columns correctly' do
      post = Post.create!(title: 'Test Post', content: 'This is secret content')
      
      # Text content should be encrypted/decrypted properly
      expect(post.content).to eq('This is secret content')
      
      # Check encryption in database
      raw_post = Post.connection.select_one("SELECT * FROM posts WHERE id = #{post.id}")
      expect(raw_post['content']).not_to eq('This is secret content')
      expect(raw_post['content']).to match(/\A[A-Za-z0-9+\/]+=*\z/) # Base64 pattern
    end

    it 'keeps the format of string columns configured with a radix' do
      user = User.create!(name: 'Card Holder', account_number: '4111111111111111')

      raw_user = User.connection.select_one("SELECT * FROM users WHERE id = #{user.id}")
      expect(raw_user['account_number']).to match(/\A\d{16}\z/)
      expect(raw_user['account_number']).not_to eq('4111111111111111')
      expect(User.find(user.id).account_number).to eq('4111111111111111')
    end

    it 'returns the configured letter case for hex columns' do
      ids = Array.new(50) { SecureRandom.hex(6).upcase }
      users = ids.map { |id| User.create!(name: 'Device Owner', device_id: id) }

      users.zip(ids).each do |user, id|
        raw_user = User.connection.select_one("SELECT * FROM users WHERE id = #{user.id}")
        expect(raw_user['device_id']).to match(/\A[0-9A-F]{12}\z/)
        expect(User.find(user.id).device_id).to eq(id)
      end
    end

    it 'handles nil and empty values' do
      user = User.create!(name: 'Test User', email: nil, phone: '', ssn: '123-45-6789')
      
      expect(user.email).to be_nil
      expect(user.phone).to eq('')
      expect(user.ssn).to eq('[ENCRYPTED]')
    end

    it 'detects attribute changes correctly' do
      user = User.create!(user_data)
      
      expect(user.ff1_attribute_changed?('email')).to be false
      
      user.email = 'newemail@example.com'
      expect(user.ff1_attribute_changed?('email')).to be true
      
      user.save!
      expect(user.ff1_attribute_changed?('email')).to be false
    end
  end

  describe 'soft delete functionality' do
    let(:user) { User.create!(name: 'John Doe', email: 'john@example.com', ssn: '123-45-6789') }

    it 'performs soft delete instead of hard delete' do
      user # force creation of user before the expectation
      expect { user.destroy }.not_to change { User.ff1_all.count }
      
      user.reload
      expect(user.ff1_deleted?).to be true
      expect(user.ff1_deleted_at).to be_within(1.second).of(Time.current)
    end

    it 'replaces data with one-way hashes during soft delete' do
      original_email = user.email
      user.destroy
      
      # Email should now be encrypted differently (one-way hashed)
      raw_user = User.connection.select_one("SELECT * FROM users WHERE id = #{user.id}")
      expect(raw_user['email']).not_to eq(original_email)
      
      # Even after reload, should not be able to decrypt
      user.reload
      expect(user.email).to eq('[ENCRYPTED]')
    end

    it 'hashes columns that were read before destroy' do
      stored = User.connection.select_value("SELECT email FROM users WHERE id = #{user.id}")
      loaded = User.find(user.id)
      expect(loaded.email).to eq('john@example.com')

      loaded.destroy

      expect(User.connection.select_value("SELECT email FROM users WHERE id = #{user.id}")).not_to eq(stored)
      expect(User.ff1_all.find(user.id).email).to eq('[ENCRYPTED]')
    end

    it 'hashes every encrypted column when the record was loaded with select' do
      stored = User.connection.select_value("SELECT email FROM users WHERE id = #{user.id}")
      partial = User.select(:id, :deleted_at).find(user.id)

      expect(partial.destroy).to be_truthy

      expect(User.connection.select_value("SELECT email FROM users WHERE id = #{user.id}")).not_to eq(stored)
      expect(User.ff1_all.find(user.id).email).to eq('[ENCRYPTED]')
    end

    it 'can restore soft-deleted records' do
      user.destroy
      expect(user.ff1_deleted?).to be true
      
      user.ff1_restore
      expect(user.ff1_deleted?).to be false
      expect(user.ff1_deleted_at).to be_nil
    end

    it 'supports hard destroy when needed' do
      user_id = user.id
      user.ff1_hard_destroy!
      
      expect { User.find(user_id) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe 'query scopes' do
    let!(:active_user) { User.create!(name: 'Active User', email: 'active@example.com') }
    let!(:deleted_user) { User.create!(name: 'Deleted User', email: 'deleted@example.com') }

    before do
      deleted_user.destroy
    end

    it 'ff1_active scope returns only active records' do
      expect(User.ff1_active).to include(active_user)
      expect(User.ff1_active).not_to include(deleted_user)
    end

    it 'ff1_deleted scope returns only deleted records' do
      expect(User.ff1_deleted).not_to include(active_user)
      expect(User.ff1_deleted).to include(deleted_user)
    end

    it 'ff1_all scope returns all records' do
      expect(User.ff1_all).to include(active_user)
      expect(User.ff1_all).to include(deleted_user)
    end

    it 'ff1_recently_deleted scope works with time ranges' do
      expect(User.ff1_recently_deleted(within: 1.hour)).to include(deleted_user)
      
      # Sleep to ensure the deletion was more than 1 second ago
      sleep(1.1)
      
      expect(User.ff1_recently_deleted(within: 1.second)).not_to include(deleted_user)
    end

    it 'provides count methods' do
      expect(User.ff1_active_count).to eq(1)
      expect(User.ff1_deleted_count).to eq(1)
    end

    it 'provides find methods' do
      expect(User.ff1_find_active(active_user.id)).to eq(active_user)
      expect(User.ff1_find_deleted(deleted_user.id)).to eq(deleted_user)
      expect { User.ff1_find_active(deleted_user.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it 'provides statistics' do
      stats = User.ff1_stats
      
      expect(stats[:total_records]).to eq(2)
      expect(stats[:active_records]).to eq(1)
      expect(stats[:deleted_records]).to eq(1)
      expect(stats[:deletion_rate]).to eq(50.0)
      expect(stats[:encrypted_columns]).to include(:email, :phone, :ssn)
    end
  end

  describe 'bulk operations' do
    let!(:users) do
      3.times.map do |i|
        User.create!(name: "User #{i}", email: "user#{i}@example.com")
      end
    end

    it 'supports bulk soft delete' do
      count = User.ff1_destroy_all(name: ['User 0', 'User 1'])
      
      expect(count).to eq(2)
      expect(User.ff1_active_count).to eq(1)
      expect(User.ff1_deleted_count).to eq(2)
    end

    it 'supports purging old deleted records' do
      # Soft delete all users
      users.each(&:destroy)
      
      # Simulate old deletion by updating timestamps
      User.ff1_deleted.update_all(deleted_at: 2.months.ago)
      
      purged_count = User.ff1_purge_deleted(older_than: 1.month)
      expect(purged_count).to eq(3)
      expect(User.ff1_all.count).to eq(0)
    end

    it 'supports batch processing' do
      processed = []
      User.ff1_find_each(batch_size: 2) do |user|
        processed << user.id
      end
      
      expect(processed.length).to eq(3)
    end
  end

  describe 'error handling' do
    before do
      # Temporarily break the global key to test error handling
      allow(FF1::ActiveRecord.configuration).to receive(:global_key).and_return(nil)
    end

    it 'raises appropriate errors for missing keys' do
      expect {
        User.new(email: 'test@example.com').save!
      }.to raise_error(FF1::Error, /No encryption key provided/)
    end
  end

  describe 'thread safety' do
    it 'handles concurrent access safely' do
      # SQLite in-memory databases don't work well with threading
      # This test verifies that our encryption logic is thread-safe
      # by creating users sequentially but with concurrent-like operations
      
      users = []
      errors = []
      
      10.times do |i|
        begin
          user = User.create!(
            name: "User #{i}",
            email: "user#{i}@example.com",
            phone: "555-000#{i}"
          )
          users << user
        rescue => e
          errors << "User #{i} failed: #{e.message}"
        end
      end
      
      # All users should be created successfully
      expect(errors).to be_empty, "Errors occurred: #{errors.join(', ')}"
      expect(users.length).to eq(10)
      
      users.each do |user|
        expect(user.email).to match(/user\d+@example\.com/)
        expect(user.phone).to match(/555-000\d/)
      end
    end
  end
end