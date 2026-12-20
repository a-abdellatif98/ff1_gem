# frozen_string_literal: true

# Customer with ff1-encrypted card number and IBAN columns.
class Customer < ApplicationRecord
  include FF1::ActiveRecord

  # A 16 digit card number stays 16 digits, and a 22 character IBAN stays
  # 22 uppercase letters and digits. See the "Why ff1" section of the
  # top-level README.
  ff1_encrypt :card_number, radix: 10
  ff1_encrypt :iban, radix: 36, letter_case: :upper
end
