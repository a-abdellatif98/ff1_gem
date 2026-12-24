# frozen_string_literal: true

# Example of FF1 ActiveRecord integration usage
# This example demonstrates how to use the FF1 gem with Rails/ActiveRecord
# for column encryption and soft delete with one-way hashes.

require 'bundler/setup'
require 'active_record'
require 'sqlite3'
require_relative '../lib/ff1'

# Configure ActiveRecord with in-memory SQLite database
ActiveRecord::Base.establish_connection(
  adapter: 'sqlite3',
  database: ':memory:'
)

# Create test schema
ActiveRecord::Schema.define do
  create_table :users do |t|
    t.string :name
    t.string :email
    t.string :phone
    t.string :ssn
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

# Configure FF1
FF1::ActiveRecord.configure do |config|
  config.global_key = SecureRandom.bytes(32)
  config.default_mode = FF1::Modes::REVERSIBLE
end

# Define models with FF1 encryption
class User < ActiveRecord::Base
  include FF1::ActiveRecord
  
  # Encrypt email and phone with reversible encryption (can decrypt)
  ff1_encrypt :email, :phone, mode: :reversible
  
  # Store only a keyed one-way hash of the SSN (cannot be decrypted)
  ff1_encrypt :ssn, mode: :one_way
  
  has_many :posts, dependent: :destroy
end

class Post < ActiveRecord::Base
  include FF1::ActiveRecord
  
  # Encrypt post content with reversible encryption
  ff1_encrypt :content, mode: :reversible
  
  belongs_to :user
end

# Demonstration
puts "🔐 FF1 ActiveRecord Integration Demo"
puts "=" * 50

# 1. Create a user with encrypted data
puts "\n1. Creating user with encrypted data..."
user = User.create!(
  name: 'John Doe',
  email: 'john@example.com',
  phone: '555-1234',
  ssn: '123-45-6789'
)

puts "✅ User created: #{user.name}"
puts "   Email: #{user.email} (decrypted)"
puts "   Phone: #{user.phone} (decrypted)" 
puts "   SSN: #{user.ssn} (one-way - shows placeholder)"

# 2. Show encrypted data in database
puts "\n2. Data in database (encrypted):"
raw_data = User.connection.select_one("SELECT email, phone, ssn FROM users WHERE id = #{user.id}")
puts "   Email in DB: #{raw_data['email']} (encrypted)"
puts "   Phone in DB: #{raw_data['phone']} (encrypted)"
puts "   SSN in DB: #{raw_data['ssn']} (encrypted)"

# 3. Create a post with encrypted content
puts "\n3. Creating post with encrypted content..."
post = Post.create!(
  title: 'Public Title',
  content: 'This is sensitive content that will be encrypted',
  user: user
)

puts "✅ Post created: #{post.title}"
puts "   Content: #{post.content} (decrypted)"

raw_post = Post.connection.select_one("SELECT content FROM posts WHERE id = #{post.id}")
puts "   Content in DB: #{raw_post['content']} (encrypted)"

# 4. Demonstrate query scopes
puts "\n4. Query scopes:"
puts "   Total users: #{User.ff1_all.count}"
puts "   Active users: #{User.ff1_active.count}"
puts "   Deleted users: #{User.ff1_deleted.count}"

# 5. Soft delete with one-way hashes
puts "\n5. Soft delete with one-way hashes..."
puts "   Before deletion - email: #{user.email}"
user.destroy

puts "✅ User soft deleted, encrypted columns replaced with one-way hashes"
puts "   After deletion - email: #{user.email} (now shows [ENCRYPTED])"
puts "   Deleted status: #{user.ff1_deleted?}"
puts "   Deleted at: #{user.ff1_deleted_at}"

# 6. Query scopes after deletion
puts "\n6. Query scopes after deletion:"
puts "   Total users: #{User.ff1_all.count}"
puts "   Active users: #{User.ff1_active.count}" 
puts "   Deleted users: #{User.ff1_deleted.count}"

# 7. Statistics
puts "\n7. FF1 Statistics:"
stats = User.ff1_stats
stats.each do |key, value|
  puts "   #{key}: #{value}"
end

# 8. Restore demonstration
puts "\n8. Restore user (data remains encrypted)..."
user.ff1_restore
puts "   Deleted status after restore: #{user.ff1_deleted?}"
puts "   Email after restore: #{user.email} (still encrypted)"

puts "\n🎉 Demo completed successfully!"
puts "The FF1 ActiveRecord integration provides seamless encryption"
puts "with soft deletion that replaces encrypted columns with one-way hashes."