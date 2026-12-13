# frozen_string_literal: true

require 'spec_helper'

# Randomized round-trip checks. Every run picks a seed and prints it with any failure.
# Reproduce one with: FF1_SEED=<seed> bundle exec rspec spec/ff1_property_spec.rb
# Run more cases with: FF1_PROPERTY_CASES=20000 bundle exec rspec spec/ff1_property_spec.rb
RSpec.describe 'Randomized round trips' do
  seed = Integer(ENV.fetch('FF1_SEED', Random.new_seed.to_s))
  cases = Integer(ENV.fetch('FF1_PROPERTY_CASES', '2000'))

  key_sizes = FF1::Cipher::KEY_SIZES
  edge_radixes = [2, 3, 8, 10, 16, 26, 36, 37, 62, 100, 255, 256, 257, 1000, 4096, 65_535, 65_536].freeze
  letter_cases = FF1::Cipher::LETTER_CASES
  printable = (33..126).map(&:chr).freeze

  let(:rng) { Random.new(seed) }

  def min_length(radix)
    length = FF1::Cipher::MIN_LENGTH
    length += 1 while radix**length < FF1::Cipher::MIN_DOMAIN_SIZE
    length
  end

  def random_key(rng, key_sizes)
    rng.bytes(key_sizes.sample(random: rng))
  end

  # Tweak lengths around the 16-byte block boundaries the PRF padding depends on
  def random_tweak(rng)
    rng.bytes([0, 1, 7, 15, 16, 17, 31, 32, 33, rng.rand(0..64)].sample(random: rng))
  end

  def random_radix(rng, edge_radixes)
    rng.rand < 0.6 ? edge_radixes.sample(random: rng) : rng.rand(2..65_536)
  end

  # Mostly the shortest legal length, plus longer and odd lengths that change the u/v split
  def random_length(rng, radix)
    shortest = min_length(radix)
    case rng.rand(4)
    when 0 then shortest
    when 1 then shortest + 1
    when 2 then shortest + rng.rand(2..12)
    else shortest + rng.rand(13..64)
    end
  end

  def check(label, seed, details, actual, expected)
    return if actual == expected

    raise RSpec::Expectations::ExpectationNotMetError,
          "#{label} failed with FF1_SEED=#{seed}\n  #{details.inspect}\n  expected: #{expected.inspect}\n  got:      #{actual.inspect}"
  end

  it "prints its seed (FF1_SEED=#{seed}, #{cases} cases)" do
    expect(seed).to be_a(Integer)
  end

  it 'round-trips numerals for random keys, radixes, lengths and tweaks' do
    cases.times do |index|
      radix = random_radix(rng, edge_radixes)
      length = random_length(rng, radix)
      key = random_key(rng, key_sizes)
      tweak = random_tweak(rng)
      numerals = Array.new(length) { rng.rand(radix) }
      details = { case: index, key_bits: key.bytesize * 8, radix: radix, length: length, tweak_bytes: tweak.bytesize }

      cipher = FF1::Cipher.new(key, radix)
      encrypted = cipher.encrypt_numerals(numerals, tweak)

      check('length', seed, details, encrypted.length, length)
      check('range', seed, details, encrypted.all? { |digit| digit.between?(0, radix - 1) }, true)
      check('determinism', seed, details, cipher.encrypt_numerals(numerals, tweak), encrypted)
      check('round trip', seed, details, cipher.decrypt_numerals(encrypted, tweak), numerals)
      check('fresh instance', seed, details, FF1::Cipher.new(key, radix).decrypt_numerals(encrypted, tweak), numerals)
    end
  end

  it 'rejects one numeral below the minimum domain size for random radixes' do
    (cases / 10).times do |index|
      radix = random_radix(rng, edge_radixes)
      too_short = min_length(radix) - 1
      next if too_short < FF1::Cipher::MIN_LENGTH

      details = { case: index, radix: radix, length: too_short }
      cipher = FF1::Cipher.new(random_key(rng, key_sizes), radix)
      error = begin
        cipher.encrypt_numerals(Array.new(too_short, 0))
        nil
      rescue FF1::Error => e
        e.message
      end
      check('domain minimum', seed, details, error&.start_with?('Domain size too small'), true)
    end
  end

  it 'round-trips strings in every letter_case with the default alphabet' do
    cases.times do |index|
      radix = rng.rand(2..36)
      letter_case = letter_cases.sample(random: rng)
      alphabet = FF1::Cipher::DEFAULT_ALPHABET[0, radix]
      length = random_length(rng, radix)
      plaintext = Array.new(length) { alphabet[rng.rand(radix)] }.join
      plaintext = plaintext.upcase if letter_case == :auto && rng.rand < 0.5
      plaintext = plaintext.chars.map { |char| rng.rand < 0.5 ? char.upcase : char }.join if letter_case != :auto
      tweak = random_tweak(rng)
      details = { case: index, radix: radix, letter_case: letter_case, plaintext: plaintext, tweak_bytes: tweak.bytesize }

      cipher = FF1::Cipher.new(random_key(rng, key_sizes), radix, letter_case: letter_case)
      encrypted = cipher.encrypt(plaintext, tweak)
      decrypted = cipher.decrypt(encrypted, tweak)
      check('length', seed, details, encrypted.length, length)

      case letter_case
      when :upper
        check('ciphertext case', seed, details, encrypted, encrypted.upcase)
        check('round trip', seed, details, decrypted, plaintext.upcase)
      when :lower
        check('ciphertext case', seed, details, encrypted, encrypted.downcase)
        check('round trip', seed, details, decrypted, plaintext.downcase)
      else
        check('ciphertext case', seed, details, encrypted,
              plaintext.match?(/[A-Z]/) ? encrypted.upcase : encrypted.downcase)
        # A ciphertext with no letters carries no case, so :auto can only promise the letters back.
        expected = encrypted.match?(/[a-z]/i) ? plaintext : plaintext.downcase
        check('round trip', seed, details, decrypted, expected)
      end
    end
  end

  it 'round-trips strings with random custom alphabets' do
    (cases / 2).times do |index|
      radix = rng.rand(2..printable.length)
      alphabet = printable.sample(radix, random: rng).join
      plaintext = Array.new(random_length(rng, radix)) { alphabet[rng.rand(radix)] }.join
      tweak = random_tweak(rng)
      details = { case: index, alphabet: alphabet, plaintext: plaintext, tweak_bytes: tweak.bytesize }

      cipher = FF1::Cipher.new(random_key(rng, key_sizes), radix, alphabet: alphabet)
      encrypted = cipher.encrypt(plaintext, tweak)
      check('alphabet', seed, details, encrypted.each_char.all? { |char| alphabet.include?(char) }, true)
      check('round trip', seed, details, cipher.decrypt(encrypted, tweak), plaintext)
    end
  end

  it 'round-trips random UTF-8 text, including NUL bytes and multibyte characters' do
    pieces = ["\u0000", "\u0080", 'a', 'Z', ' ', 'é', 'ß', '中', '😀', "\n", '=', '+'].freeze
    (cases / 2).times do |index|
      text = Array.new(rng.rand(1..80)) { pieces.sample(random: rng) }.join
      tweak = random_tweak(rng)
      details = { case: index, text: text, tweak_bytes: tweak.bytesize }

      cipher = FF1::Cipher.new(random_key(rng, key_sizes), 10)
      encrypted = cipher.encrypt_text(text, tweak)
      check('base64', seed, details, encrypted.match?(%r{\A[A-Za-z0-9+/]+={0,2}\z}), true)
      check('round trip', seed, details, cipher.decrypt_text(encrypted, tweak), text)
    end
  end

  it 'keeps one-way output deterministic, in range and not reversible' do
    (cases / 2).times do |index|
      radix = random_radix(rng, edge_radixes)
      length = random_length(rng, radix)
      key = random_key(rng, key_sizes)
      tweak = random_tweak(rng)
      numerals = Array.new(length) { rng.rand(radix) }
      details = { case: index, radix: radix, length: length, tweak_bytes: tweak.bytesize }

      cipher = FF1::Cipher.new(key, radix, :one_way)
      hashed = cipher.encrypt_numerals(numerals, tweak)
      check('length', seed, details, hashed.length, length)
      check('range', seed, details, hashed.all? { |digit| digit.between?(0, radix - 1) }, true)
      check('determinism', seed, details, FF1::Cipher.new(key, radix, :one_way).encrypt_numerals(numerals, tweak), hashed)
      check('decrypt refused', seed, details, (cipher.decrypt_numerals(hashed, tweak) rescue :refused), :refused)
    end
  end

  describe FF1::FF31Cipher do
    def random_ff31_length(rng, radix, cipher)
      shortest = min_length(radix)
      rng.rand < 0.3 ? [shortest, cipher.max_length].sample(random: rng) : rng.rand(shortest..cipher.max_length)
    end

    it 'round-trips numerals for random keys, radixes, lengths and tweaks' do
      cases.times do |index|
        radix = random_radix(rng, edge_radixes)
        key = random_key(rng, key_sizes)
        cipher = FF1::FF31Cipher.new(key, radix)
        length = random_ff31_length(rng, radix, cipher)
        tweak = rng.bytes(FF1::FF31Cipher::TWEAK_BYTES)
        numerals = Array.new(length) { rng.rand(radix) }
        details = { case: index, key_bits: key.bytesize * 8, radix: radix, length: length, tweak: tweak.unpack1('H*') }

        encrypted = cipher.encrypt_numerals(numerals, tweak)
        check('length', seed, details, encrypted.length, length)
        check('range', seed, details, encrypted.all? { |digit| digit.between?(0, radix - 1) }, true)
        check('determinism', seed, details, cipher.encrypt_numerals(numerals, tweak), encrypted)
        check('round trip', seed, details, cipher.decrypt_numerals(encrypted, tweak), numerals)
        check('fresh instance', seed, details, FF1::FF31Cipher.new(key, radix).decrypt_numerals(encrypted, tweak), numerals)
      end
    end

    it 'rejects one numeral past the maximum length or below the minimum domain size' do
      (cases / 10).times do |index|
        radix = random_radix(rng, edge_radixes)
        cipher = FF1::FF31Cipher.new(random_key(rng, key_sizes), radix)
        tweak = rng.bytes(FF1::FF31Cipher::TWEAK_BYTES)
        details = { case: index, radix: radix, max_length: cipher.max_length }
        lengths = { 'at most' => cipher.max_length + 1, 'Domain size too small' => min_length(radix) - 1 }

        lengths.each do |message, length|
          next if length < FF1::FF31Cipher::MIN_LENGTH

          error = begin
            cipher.encrypt_numerals(Array.new(length, 0), tweak)
            nil
          rescue FF1::Error => e
            e.message
          end
          check(message, seed, details.merge(length: length), error&.include?(message), true)
        end
      end
    end

    it 'round-trips strings with random custom alphabets and default-alphabet letter cases' do
      (cases / 2).times do |index|
        if rng.rand < 0.5
          radix = rng.rand(2..printable.length)
          options = { alphabet: printable.sample(radix, random: rng).join }
          alphabet = options[:alphabet]
        else
          radix = rng.rand(2..36)
          options = { letter_case: %i[lower upper].sample(random: rng) }
          alphabet = FF1::Cipher::DEFAULT_ALPHABET[0, radix]
        end
        cipher = FF1::FF31Cipher.new(random_key(rng, key_sizes), radix, **options)
        plaintext = Array.new(random_ff31_length(rng, radix, cipher)) { alphabet[rng.rand(radix)] }.join
        tweak = rng.bytes(FF1::FF31Cipher::TWEAK_BYTES)
        details = { case: index, radix: radix, options: options, plaintext: plaintext, tweak: tweak.unpack1('H*') }

        encrypted = cipher.encrypt(plaintext, tweak)
        expected = options[:letter_case] == :upper ? plaintext.upcase : plaintext
        check('length', seed, details, encrypted.length, plaintext.length)
        check('round trip', seed, details, cipher.decrypt(encrypted, tweak), expected)
      end
    end
  end
end
