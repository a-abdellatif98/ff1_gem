# frozen_string_literal: true

require 'spec_helper'
require 'pp'
require 'ff1/legacy/v1_cipher'

RSpec.describe FF1::HiddenKeys do
  key = '0123456789abcdefghijklmnopqrstuv'
  one_way_key = OpenSSL::HMAC.digest('SHA256', key, FF1::Cipher::ONE_WAY_LABEL)
  # FF3-1 keeps the key reversed, and inspect escapes binary strings
  secrets = [key, key.reverse, one_way_key.inspect[1..-2]]

  {
    FF1::Cipher.new(key, 10) => '#<FF1::Cipher radix=10 mode=:reversible letter_case=:auto (keys hidden)>',
    FF1::Cipher.new(key, 16, :one_way, letter_case: :upper) =>
      '#<FF1::Cipher radix=16 mode=:one_way letter_case=:upper (keys hidden)>',
    FF1::FF31Cipher.new(key, 10) => '#<FF1::FF31Cipher radix=10 letter_case=:auto (keys hidden)>',
    FF1::Legacy::V1Cipher.new(key, 10) => '#<FF1::Legacy::V1Cipher radix=10 (keys hidden)>'
  }.each do |object, expected|
    it "prints #{expected}" do
      expect(object.inspect).to eq(expected)
    end

    it "keeps the key out of pp and of objects that hold #{expected}" do
      printed = [object.pretty_inspect, [object].inspect, Struct.new(:cipher).new(object).inspect].join

      secrets.each { |secret| expect(printed).not_to include(secret) }
    end
  end
end
