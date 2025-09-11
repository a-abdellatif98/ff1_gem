#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative '../lib/ff1'
require 'securerandom'

puts 'FF1 Format Preserving Encryption - Basic Usage Examples'
puts '=' * 60

# Create a secure random key
key = SecureRandom.bytes(16) # 128-bit key
puts "Generated 128-bit key: #{key.unpack1('H*')}"

# Example 1: Credit Card Number Encryption
puts "\n1. Credit Card Number Encryption"
puts '-' * 40
cipher = FF1::Cipher.new(key, 10)
cc_number = '4111111111111111'
encrypted_cc = cipher.encrypt(cc_number)
decrypted_cc = cipher.decrypt(encrypted_cc)

puts "Original:  #{cc_number}"
puts "Encrypted: #{encrypted_cc}"
puts "Decrypted: #{decrypted_cc}"
puts "Match: #{cc_number == decrypted_cc}"

# Example 2: Social Security Number with Tweak
puts "\n2. Social Security Number with Tweak"
puts '-' * 40
ssn = '123456789'
tweak = 'user_id_12345'
encrypted_ssn = cipher.encrypt(ssn, tweak)
decrypted_ssn = cipher.decrypt(encrypted_ssn, tweak)

puts "Original:  #{ssn}"
puts "Tweak:     #{tweak}"
puts "Encrypted: #{encrypted_ssn}"
puts "Decrypted: #{decrypted_ssn}"
puts "Match: #{ssn == decrypted_ssn}"

# Example 3: Hexadecimal Data
puts "\n3. Hexadecimal Data Encryption"
puts '-' * 40
hex_cipher = FF1::Cipher.new(key, 16)
hex_data = 'ABCDEF123456'
encrypted_hex = hex_cipher.encrypt(hex_data)
decrypted_hex = hex_cipher.decrypt(encrypted_hex)

puts "Original:  #{hex_data}"
puts "Encrypted: #{encrypted_hex}"
puts "Decrypted: #{decrypted_hex}"
puts "Match: #{hex_data == decrypted_hex}"

# Example 4: Different Input Lengths
puts "\n4. Various Input Lengths"
puts '-' * 40
test_inputs = %w[12345 1234567890 123456789012345]

test_inputs.each do |input|
  encrypted = cipher.encrypt(input)
  decrypted = cipher.decrypt(encrypted)
  puts "#{input} -> #{encrypted} -> #{decrypted} (#{input == decrypted ? 'OK' : 'FAIL'})"
end

# Example 5: Error Handling
puts "\n5. Error Handling Examples"
puts '-' * 40

# Too short input
begin
  cipher.encrypt('1')
rescue FF1::Error => e
  puts "Short input error: #{e.message}"
end

# Invalid character
begin
  cipher.encrypt('123A') # 'A' is invalid for radix 10
rescue FF1::Error => e
  puts "Invalid character error: #{e.message}"
end

# Invalid key length
begin
  bad_key = 'short'
  FF1::Cipher.new(bad_key, 10)
rescue FF1::Error => e
  puts "Invalid key error: #{e.message}"
end

puts "\nAll examples completed successfully!"
