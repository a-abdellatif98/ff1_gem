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

# Example 6: Text Encryption (NEW FEATURE)
puts "\n6. Text Encryption Examples"
puts '-' * 40

# Simple text encryption
simple_text = 'Hello, World!'
encrypted_text = cipher.encrypt_text(simple_text)
decrypted_text = cipher.decrypt_text(encrypted_text)

puts "Original text:  '#{simple_text}'"
puts "Encrypted (B64): #{encrypted_text}"
puts "Decrypted text: '#{decrypted_text}'"
puts "Match: #{simple_text == decrypted_text}"

# Text with special characters and Unicode
unicode_text = "Hello! 🌍 Special chars: @#$%^&*()_+={[}]|\\:;\"'<,>.?/~`"
encrypted_unicode = cipher.encrypt_text(unicode_text)
decrypted_unicode = cipher.decrypt_text(encrypted_unicode)

puts "\nUnicode text example:"
puts "Original:  '#{unicode_text}'"
puts "Encrypted: #{encrypted_unicode}"
puts "Decrypted: '#{decrypted_unicode}'"
puts "Match: #{unicode_text == decrypted_unicode}"

# Long text encryption
long_text = "This is a much longer piece of text that demonstrates the FF1 cipher's ability to handle arbitrary text content while maintaining the security properties of format-preserving encryption. The text can contain any UTF-8 characters including numbers 123456789, symbols !@#$%^&*(), and even emojis 🚀🔐💻."
encrypted_long = cipher.encrypt_text(long_text)
decrypted_long = cipher.decrypt_text(encrypted_long)

puts "\nLong text example:"
puts "Original length: #{long_text.length} characters"
puts "Encrypted length: #{encrypted_long.length} characters (base64)"
puts "First 100 chars: '#{long_text[0...100]}...'"
puts "Decrypted match: #{long_text == decrypted_long}"

# Text with tweak
secret_message = 'This is a secret message that should be encrypted with a specific context.'
context_tweak = 'user_session_12345'
encrypted_with_tweak = cipher.encrypt_text(secret_message, context_tweak)
decrypted_with_tweak = cipher.decrypt_text(encrypted_with_tweak, context_tweak)

puts "\nText encryption with tweak:"
puts "Message:  '#{secret_message}'"
puts "Tweak:    '#{context_tweak}'"
puts "Encrypted: #{encrypted_with_tweak}"
puts "Decrypted: '#{decrypted_with_tweak}'"
puts "Match: #{secret_message == decrypted_with_tweak}"

# Demonstrate irreversible mode for text
puts "\n7. Irreversible Text Encryption (GDPR Compliance)"
puts '-' * 40

irreversible_cipher = FF1::Cipher.new(key, 10, FF1::Modes::IRREVERSIBLE)
sensitive_text = 'Personal data that needs to be securely deleted: John Doe, SSN: 123-45-6789'
irreversible_encrypted = irreversible_cipher.encrypt_text(sensitive_text)

puts "Original sensitive text: '#{sensitive_text}'"
puts "Irreversibly encrypted:  #{irreversible_encrypted}"
puts "Cannot decrypt: #{irreversible_cipher.irreversible?}"

# This would raise an error:
# irreversible_cipher.decrypt_text(irreversible_encrypted)

puts "\nAll examples completed successfully!"
