# frozen_string_literal: true

require 'spec_helper'
require 'securerandom'
require 'ff1/legacy/v1_cipher'

RSpec.describe FF1::Cipher do
  let(:key) { SecureRandom.bytes(32) }

  # NIST FF1 samples 1-9 (FF1samples.pdf). The decimal tweak is the ASCII string "9876543210".
  nist_key128 = '2B7E151628AED2A6ABF7158809CF4F3C'
  nist_key192 = "#{nist_key128}EF4359D8D580AA4F"
  nist_key256 = "#{nist_key192}7F036D6F04FC6A94"
  decimal_tweak = '9876543210'
  alpha_tweak = ['3737373770717273373737'].pack('H*')
  nist_samples = [
    [1, nist_key128, 10, '', '0123456789', '2433477484'],
    [2, nist_key128, 10, decimal_tweak, '0123456789', '6124200773'],
    [3, nist_key128, 36, alpha_tweak, '0123456789abcdefghi', 'a9tv40mll9kdu509eum'],
    [4, nist_key192, 10, '', '0123456789', '2830668132'],
    [5, nist_key192, 10, decimal_tweak, '0123456789', '2496655549'],
    [6, nist_key192, 36, alpha_tweak, '0123456789abcdefghi', 'xbj3kv35jrawxv32ysr'],
    [7, nist_key256, 10, '', '0123456789', '6657667009'],
    [8, nist_key256, 10, decimal_tweak, '0123456789', '1001623463'],
    [9, nist_key256, 36, alpha_tweak, '0123456789abcdefghi', 'xs8a0azh2avyalyzuwd']
  ]

  describe 'NIST SP 800-38G sample vectors' do
    nist_samples.each do |number, hex_key, radix, tweak, plaintext, ciphertext|
      it "matches sample #{number}" do
        cipher = described_class.new([hex_key].pack('H*'), radix)
        expect(cipher.encrypt(plaintext, tweak)).to eq(ciphertext)
        expect(cipher.decrypt(ciphertext, tweak)).to eq(plaintext)
      end
    end

    it 'matches sample 1 through the numerals API' do
      cipher = described_class.new([nist_key128].pack('H*'), 10)
      expect(cipher.encrypt_numerals([0, 1, 2, 3, 4, 5, 6, 7, 8, 9])).to eq([2, 4, 3, 3, 4, 7, 7, 4, 8, 4])
    end
  end

  describe 'initialization' do
    it 'accepts AES-128, AES-192 and AES-256 keys' do
      [16, 24, 32].each { |size| expect { described_class.new(SecureRandom.bytes(size)) }.not_to raise_error }
    end

    it 'rejects other key sizes and non-string keys' do
      expect { described_class.new(SecureRandom.bytes(15)) }.to raise_error(FF1::Error, /key length/)
      expect { described_class.new(nil) }.to raise_error(FF1::Error, /Key must be a String/)
    end

    it 'rejects a radix outside 2..65536' do
      [1, 65_537, '10', nil].each do |radix|
        expect { described_class.new(key, radix) }.to raise_error(FF1::Error, /Invalid radix/)
      end
    end

    it 'rejects unknown modes' do
      expect { described_class.new(key, 10, :sometimes) }.to raise_error(FF1::Error, /Unknown mode/)
    end

    it 'rejects an alphabet of the wrong size or with repeated characters' do
      expect { described_class.new(key, 4, alphabet: 'abc') }.to raise_error(FF1::Error, /exactly 4/)
      expect { described_class.new(key, 4, alphabet: 'abca') }.to raise_error(FF1::Error, /distinct/)
    end

    it 'is frozen, so one instance can be shared' do
      expect(described_class.new(key)).to be_frozen
    end

    it 'does not keep a reference to the caller key string' do
      raw = SecureRandom.bytes(32)
      cipher = described_class.new(raw.dup, 10)
      expected = cipher.encrypt('1234567890')
      expect(described_class.new(raw, 10).encrypt('1234567890')).to eq(expected)
    end
  end

  describe 'reversible mode' do
    subject(:cipher) { described_class.new(key, 10) }

    it 'round-trips and preserves length' do
      ['000000', '1234567890', '4111111111111111', '9' * 64].each do |plaintext|
        encrypted = cipher.encrypt(plaintext)
        expect(encrypted.length).to eq(plaintext.length)
        expect(encrypted).to match(/\A\d+\z/)
        expect(cipher.decrypt(encrypted)).to eq(plaintext)
      end
    end

    it 'is deterministic for the same key and tweak' do
      expect(cipher.encrypt('1234567890', 't')).to eq(cipher.encrypt('1234567890', 't'))
    end

    it 'changes output when the tweak or key changes' do
      base = cipher.encrypt('1234567890', 'a')
      expect(cipher.encrypt('1234567890', 'b')).not_to eq(base)
      expect(described_class.new(SecureRandom.bytes(32)).encrypt('1234567890', 'a')).not_to eq(base)
    end

    it 'needs the same tweak to decrypt' do
      encrypted = cipher.encrypt('1234567890', 'a')
      expect(cipher.decrypt(encrypted, 'b')).not_to eq('1234567890')
    end

    it 'enforces the one million minimum domain size' do
      expect { cipher.encrypt('12345') }.to raise_error(FF1::Error, /Domain size too small/)
      expect(cipher.decrypt(cipher.encrypt('123456'))).to eq('123456')
    end

    it 'rejects characters outside the alphabet' do
      expect { cipher.encrypt('12345-6789') }.to raise_error(FF1::Error, /Invalid character "-"/)
    end

    it 'rejects nil, non-string input and non-string tweaks' do
      expect { cipher.encrypt(nil) }.to raise_error(FF1::Error, /nil/)
      expect { cipher.encrypt(1_234_567) }.to raise_error(FF1::Error, /String/)
      expect { cipher.encrypt('1234567', nil) }.to raise_error(FF1::Error, /Tweak must be a String/)
    end

    it 'round-trips random inputs across radixes and lengths' do
      [2, 8, 10, 16, 26, 36].each do |radix|
        radix_cipher = described_class.new(key, radix)
        min_length = (Math.log(FF1::Cipher::MIN_DOMAIN_SIZE) / Math.log(radix)).ceil
        [min_length, min_length + 1, 33, 100].each do |length|
          numerals = Array.new(length) { rand(radix) }
          encrypted = radix_cipher.encrypt_numerals(numerals, 'tweak')
          expect(encrypted.length).to eq(length)
          expect(radix_cipher.decrypt_numerals(encrypted, 'tweak')).to eq(numerals)
        end
      end
    end
  end

  describe 'letter case and alphabets' do
    let(:fixed_key) { ['2B7E151628AED2A6ABF7158809CF4F3C'].pack('H*') }

    it 'keeps lowercase input lowercase and uppercase input uppercase' do
      cipher = described_class.new(fixed_key, 16)
      lower = cipher.encrypt('deadbeef')
      upper = cipher.encrypt('DEADBEEF')
      expect(lower).to eq('1c9079df')
      expect(upper).to eq('1C9079DF')
      expect(cipher.decrypt(upper)).to eq('DEADBEEF')
    end

    it 'falls back to lowercase in :auto when the input has no letters' do
      cipher = described_class.new(fixed_key, 16)
      ciphertext = cipher.encrypt('DEADBEEF', 't0')
      expect(ciphertext).to eq('84290115')
      expect(cipher.decrypt(ciphertext, 't0')).to eq('deadbeef')
    end

    it 'always returns the case that letter_case asks for' do
      upper = described_class.new(fixed_key, 16, letter_case: :upper)
      lower = described_class.new(fixed_key, 16, letter_case: :lower)
      expect(upper.decrypt(upper.encrypt('DEADBEEF', 't0'), 't0')).to eq('DEADBEEF')
      expect(upper.encrypt('deadbeef')).to eq('1C9079DF')
      expect(lower.encrypt('DEADBEEF')).to eq('1c9079df')
      expect(upper.encrypt('DeadBeef')).to eq('1C9079DF')
    end

    it 'round-trips random hex in every letter_case' do
      %i[auto lower upper].each do |letter_case|
        cipher = described_class.new(key, 16, letter_case: letter_case)
        100.times do
          plaintext = SecureRandom.hex(4)
          plaintext = plaintext.upcase if letter_case == :upper
          expect(cipher.decrypt(cipher.encrypt(plaintext, 'x'), 'x')).to eq(plaintext)
        end
      end
    end

    it 'rejects an unknown letter_case' do
      expect { described_class.new(key, 16, letter_case: :title) }.to raise_error(FF1::Error, /letter_case must be/)
    end

    it 'rejects letter_case with a custom alphabet' do
      expect { described_class.new(key, 16, alphabet: '0123456789ABCDEF', letter_case: :upper) }
        .to raise_error(FF1::Error, /only applies to the default alphabet/)
    end

    it 'rejects mixed case with the default alphabet' do
      expect { described_class.new(key, 36).encrypt('AbC123') }.to raise_error(FF1::Error, /mixes upper and lower/)
    end

    it 'uses a custom alphabet exactly, case included' do
      alphabet = [*'0'..'9', *'a'..'z', *'A'..'Z'].join
      cipher = described_class.new(key, 62, alphabet: alphabet)
      encrypted = cipher.encrypt('AbC123xyz')
      expect(encrypted).to match(/\A[0-9a-zA-Z]{9}\z/)
      expect(cipher.decrypt(encrypted)).to eq('AbC123xyz')
    end

    it 'asks for an alphabet when the radix is above 36' do
      expect { described_class.new(key, 62).encrypt('abc123') }.to raise_error(FF1::Error, /needs an alphabet/)
    end

    it 'supports radix up to 65536 through the numerals API' do
      cipher = described_class.new(key, 65_536)
      numerals = [0, 65_535, 300, 7, 12_345]
      expect(cipher.decrypt_numerals(cipher.encrypt_numerals(numerals))).to eq(numerals)
    end

    it 'rejects numerals outside the radix' do
      expect { described_class.new(key, 10).encrypt_numerals([1, 2, 3, 4, 5, 10]) }
        .to raise_error(FF1::Error, /0\.\.\.10/)
    end
  end

  describe 'text mode' do
    subject(:cipher) { described_class.new(key, 10) }

    it 'round-trips UTF-8 text of any length' do
      ['a', 'ab', 'abc', 'hello world', 'héllo 世界 👋', "trailing\u0000\u0000", 'x' * 500].each do |text|
        encrypted = cipher.encrypt_text(text, 'tweak')
        expect(encrypted).to match(%r{\A[A-Za-z0-9+/]+=*\z})
        expect(cipher.decrypt_text(encrypted, 'tweak')).to eq(text)
      end
    end

    it 'does not leave plaintext readable in long texts' do
      text = 'Patient: Jane Doe, diagnosis: type 2 diabetes, account 1234567890, notes follow here.'
      raw = cipher.encrypt_text(text).unpack1('m0')
      same_positions = text.bytes.zip(raw.bytes).count { |left, right| left == right }
      expect(same_positions).to be < 8
      expect(raw).not_to include('Jane Doe')
      expect(raw).not_to include('1234567890')
    end

    it 'changes every part of the output when one byte changes' do
      first = cipher.encrypt_text('a' * 100).unpack1('m0').bytes
      second = cipher.encrypt_text("#{'a' * 99}b").unpack1('m0').bytes
      expect(first.zip(second).count { |left, right| left == right }).to be < 8
    end

    it 'rejects nil, empty and invalid UTF-8 text' do
      expect { cipher.encrypt_text(nil) }.to raise_error(FF1::Error, /nil/)
      expect { cipher.encrypt_text('') }.to raise_error(FF1::Error, /empty/)
      expect { cipher.encrypt_text("\xFF\xFE".b) }.to raise_error(FF1::Error, /UTF-8/)
    end

    it 'rejects corrupted ciphertext' do
      expect { cipher.decrypt_text('not base64!') }.to raise_error(FF1::Error, /base64/)
      unpadded = described_class.new(key, 256).encrypt_numerals([1, 2, 3]).pack('C*')
      expect { cipher.decrypt_text([unpadded].pack('m0')) }.to raise_error(FF1::Error, /padding/)
    end
  end

  describe 'one-way mode' do
    subject(:cipher) { described_class.new(key, 10, FF1::Modes::ONE_WAY) }

    it 'keeps the format and is deterministic' do
      output = cipher.encrypt('4111111111111111', 'card')
      expect(output).to match(/\A\d{16}\z/)
      expect(cipher.encrypt('4111111111111111', 'card')).to eq(output)
      expect(cipher.encrypt('4111111111111111', 'other')).not_to eq(output)
    end

    it 'differs from reversible output and cannot be decrypted' do
      reversible = described_class.new(key, 10)
      expect(cipher.encrypt('1234567890')).not_to eq(reversible.encrypt('1234567890'))
      expect { cipher.decrypt('1234567890') }.to raise_error(FF1::Error, /one-way/)
      expect { cipher.decrypt_text('abcd') }.to raise_error(FF1::Error, /one-way/)
      expect { cipher.decrypt_numerals([1, 2, 3, 4, 5, 6]) }.to raise_error(FF1::Error, /one-way/)
    end

    it 'hashes text into Base64 deterministically' do
      expect(cipher.encrypt_text('jane@example.com')).to eq(cipher.encrypt_text('jane@example.com'))
    end

    it 'reports its mode' do
      expect(cipher).to be_one_way
      expect(cipher).to be_irreversible
      expect(cipher).not_to be_reversible
    end

    it 'still accepts the deprecated :irreversible name, warning once' do
      FF1::Modes.instance_variable_set(:@irreversible_warned, false)
      expect(FF1::Modes).to receive(:warn).once.with(/deprecated/)
      2.times { expect(described_class.new(key, 10, :irreversible).mode).to eq(:one_way) }
    end
  end

  describe 'internal direction check' do
    it 'raises ArgumentError for a direction other than :encrypt or :decrypt' do
      expect { described_class.new(key, 10).send(:transform, [1, 2, 3, 4, 5, 6], '', 10, :sideways) }
        .to raise_error(ArgumentError, /Invalid direction: :sideways/)
    end
  end

  describe 'thread safety' do
    it 'gives the same results when one instance is shared by many threads' do
      cipher = described_class.new(key, 10)
      one_way = described_class.new(key, 10, :one_way)
      expected = [cipher.encrypt('1234567890'), cipher.encrypt_text('hello there'), one_way.encrypt('1234567890')]

      results = Array.new(8) do
        Thread.new do
          Array.new(25) { [cipher.encrypt('1234567890'), cipher.encrypt_text('hello there'), one_way.encrypt('1234567890')] }
        end
      end.flat_map(&:value)

      expect(results.uniq).to eq([expected])
    end
  end
end

RSpec.describe FF1::Legacy::V1Cipher do
  # Produced by ff1 1.2.12 with this key, to keep the upgrade path tested.
  let(:key) { ['2B7E151628AED2A6ABF7158809CF4F3C'].pack('H*') }

  it 'decrypts 1.x digit ciphertext' do
    expect(described_class.new(key, 10).decrypt('4841999724627525', 'User:card')).to eq('4111111111111111')
  end

  it 'decrypts 1.x alphanumeric ciphertext' do
    expect(described_class.new(key, 36).decrypt('C1V7ZTKZ')).to eq('AB12CD34')
  end

  it 'decrypts 1.x text ciphertext' do
    cipher = described_class.new(key, 10)
    expect(cipher.decrypt_text('XSyx8LwtFsC8kpJPxxDZNQ==', 'User:email')).to eq('jane@example.com')
    expect(cipher.decrypt_text('rpYl3ppq')).to eq('héllo')
  end

  it 'has no encrypt method' do
    expect(described_class.new(key)).not_to respond_to(:encrypt)
  end
end
