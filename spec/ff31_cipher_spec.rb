# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'securerandom'

RSpec.describe FF1::FF31Cipher do
  let(:key) { SecureRandom.bytes(32) }
  let(:tweak) { SecureRandom.bytes(7) }
  let(:fixed_key) { ['2B7E151628AED2A6ABF7158809CF4F3C'].pack('H*') }
  let(:fixed_tweak) { ['D8E7920AFA330A'].pack('H*') }

  # NIST's ACVP FF3-1 vectors: AES-128/192/256, radix 10, 26 and 64, lengths 10 up to the maximum.
  acvp = JSON.parse(File.read(File.join(__dir__, 'fixtures', 'ff3_1_nist_acvp.json')))

  describe 'NIST ACVP FF3-1 vectors' do
    acvp['testGroups'].each do |group|
      it "matches group #{group['tgId']} (#{group['direction']}, AES-#{group['keyLen']}, radix #{group['radix']})" do
        group['tests'].each do |test|
          cipher = described_class.new([test['key']].pack('H*'), group['radix'], alphabet: group['alphabet'])
          tweak = [test['tweak']].pack('H*')
          if group['direction'] == 'encrypt'
            expect(cipher.encrypt(test['pt'], tweak)).to eq(test['ct']), "tcId #{test['tcId']}"
          else
            expect(cipher.decrypt(test['ct'], tweak)).to eq(test['pt']), "tcId #{test['tcId']}"
          end
        end
      end
    end

    it 'covers all 450 published cases' do
      expect(acvp['testGroups'].sum { |group| group['tests'].length }).to eq(450)
    end
  end

  describe 'initialization' do
    it 'accepts AES-128, AES-192 and AES-256 keys' do
      [16, 24, 32].each { |size| expect { described_class.new(SecureRandom.bytes(size)) }.not_to raise_error }
    end

    it 'rejects other key sizes, radixes and alphabets like FF1::Cipher' do
      expect { described_class.new(SecureRandom.bytes(15)) }.to raise_error(FF1::Error, /key length/)
      expect { described_class.new(key, 65_537) }.to raise_error(FF1::Error, /Invalid radix/)
      expect { described_class.new(key, 4, alphabet: 'abca') }.to raise_error(FF1::Error, /distinct/)
      expect { described_class.new(key, 10, letter_case: :title) }.to raise_error(FF1::Error, /letter_case/)
    end

    it 'is frozen, so one instance can be shared' do
      expect(described_class.new(key)).to be_frozen
    end

    it 'caps the length at 2 * floor(log_radix(2**96))' do
      { 2 => 192, 10 => 56, 26 => 40, 36 => 36, 64 => 32, 256 => 24, 65_536 => 12 }.each do |radix, max_length|
        expect(described_class.new(key, radix).max_length).to eq(max_length), "radix #{radix}"
      end
    end
  end

  describe 'encryption' do
    subject(:cipher) { described_class.new(key, 10) }

    it 'round-trips and preserves length up to the maximum' do
      ['000000', '1234567890', '4111111111111111', '9' * 55, '7' * 56].each do |plaintext|
        encrypted = cipher.encrypt(plaintext, tweak)
        expect(encrypted.length).to eq(plaintext.length)
        expect(encrypted).to match(/\A\d+\z/)
        expect(cipher.decrypt(encrypted, tweak)).to eq(plaintext)
      end
    end

    it 'defaults to an all-zero tweak' do
      zero = "\x00" * 7
      expect(cipher.encrypt('1234567890')).to eq(cipher.encrypt('1234567890', zero))
      expect(cipher.decrypt(cipher.encrypt('1234567890'))).to eq('1234567890')
    end

    it 'changes output when the tweak, the key or the algorithm changes' do
      fixed = described_class.new(fixed_key, 10)
      base = fixed.encrypt('1234567890', fixed_tweak)
      other_tweak = fixed_tweak.dup.tap { |bytes| bytes.setbyte(3, bytes.getbyte(3) ^ 0x01) }
      expect(fixed.encrypt('1234567890', other_tweak)).not_to eq(base)
      expect(described_class.new(fixed_key.reverse, 10).encrypt('1234567890', fixed_tweak)).not_to eq(base)
      expect(FF1::Cipher.new(fixed_key, 10).encrypt('1234567890', fixed_tweak)).not_to eq(base)
    end

    it 'needs exactly 7 tweak bytes' do
      expect { cipher.encrypt('1234567890', "\x00" * 6) }.to raise_error(FF1::Error, /exactly 7 bytes/)
      expect { cipher.encrypt('1234567890', "\x00" * 8) }.to raise_error(FF1::Error, /exactly 7 bytes/)
      expect { cipher.decrypt('1234567890', '') }.to raise_error(FF1::Error, /exactly 7 bytes/)
      expect { cipher.encrypt('1234567890', nil) }.to raise_error(FF1::Error, /Tweak must be a String/)
    end

    it 'enforces the one million minimum domain size and the maximum length' do
      expect { cipher.encrypt('12345', tweak) }.to raise_error(FF1::Error, /Domain size too small/)
      expect { cipher.encrypt('1' * 57, tweak) }.to raise_error(FF1::Error, /at most 56/)
      expect { cipher.decrypt('1' * 57, tweak) }.to raise_error(FF1::Error, /at most 56/)
    end

    it 'rejects characters outside the alphabet and invalid numerals' do
      expect { cipher.encrypt('12345-6789', tweak) }.to raise_error(FF1::Error, /Invalid character "-"/)
      expect { cipher.encrypt_numerals([1, 2, 3, 4, 5, 10], tweak) }.to raise_error(FF1::Error, /0\.\.\.10/)
    end

    it 'works on numerals for radixes without an alphabet' do
      wide = described_class.new(key, 65_536)
      numerals = [0, 65_535, 1, 40_000]
      encrypted = wide.encrypt_numerals(numerals, tweak)
      expect(encrypted.length).to eq(4)
      expect(wide.decrypt_numerals(encrypted, tweak)).to eq(numerals)
      expect { wide.encrypt('ab', tweak) }.to raise_error(FF1::Error, /needs an alphabet/)
    end

    it 'keeps letter case like FF1::Cipher' do
      hex = described_class.new(fixed_key, 16)
      expect(hex.encrypt('DEADBEEF', fixed_tweak)).to match(/\A[0-9A-F]+\z/)
      expect(hex.decrypt(hex.encrypt('deadbeef', fixed_tweak), fixed_tweak)).to eq('deadbeef')
      upper = described_class.new(fixed_key, 36, letter_case: :upper)
      expect(upper.encrypt('abc123xyz', fixed_tweak)).to eq(upper.encrypt('ABC123XYZ', fixed_tweak))
      expect(upper.encrypt('abc123xyz', fixed_tweak)).to match(/\A[0-9A-Z]+\z/)
    end
  end
end
