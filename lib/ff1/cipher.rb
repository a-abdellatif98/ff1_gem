# frozen_string_literal: true

require 'openssl'

module FF1
  # FF1 format-preserving encryption as specified in NIST SP 800-38G (Algorithms 7 and 8),
  # plus a keyed one-way mode. Instances are immutable and safe to share across threads.
  #
  # @example Digits
  #   cipher = FF1::Cipher.new(key, 10)
  #   token = cipher.encrypt('4111111111111111', 'card')
  #   cipher.decrypt(token, 'card') # => "4111111111111111"
  class Cipher
    ROUNDS = 10
    MIN_RADIX = 2
    MAX_RADIX = 65_536
    MIN_LENGTH = 2
    MAX_LENGTH = (2**32) - 1
    # SP 800-38G requires radix**minlen >= 100; the Revision 1 drafts raise it to one million.
    MIN_DOMAIN_SIZE = 1_000_000
    KEY_SIZES = [16, 24, 32].freeze
    DEFAULT_ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyz'
    TEXT_RADIX = 256
    # ISO/IEC 7816-4 style padding; 3 bytes is the shortest radix-256 input above MIN_DOMAIN_SIZE.
    TEXT_PAD_BYTE = 0x80
    TEXT_MIN_BYTES = 3
    ONE_WAY_LABEL = 'ff1 one-way mode v2'
    LETTER_CASES = %i[auto lower upper].freeze

    attr_reader :radix, :mode, :alphabet, :letter_case

    # @param key [String] AES key, 16, 24 or 32 bytes
    # @param radix [Integer] 2..65536
    # @param mode [Symbol] :reversible or :one_way (:irreversible is a deprecated alias)
    # @param alphabet [String, nil] one character per numeral, required for string input when radix > 36
    # @param letter_case [Symbol] :auto copies the input's case, :lower or :upper fixes the output's case
    def initialize(key, radix = 10, mode = Modes::REVERSIBLE, alphabet: nil, letter_case: :auto)
      @key = validate_key(key)
      @radix = validate_radix(radix)
      @mode = Modes.normalize(mode)
      @alphabet = build_alphabet(alphabet)
      @letter_case = validate_letter_case(letter_case)
      @alphabet_index = @alphabet&.each_char&.with_index&.to_h&.freeze
      @one_way_key = OpenSSL::HMAC.digest('SHA256', @key, ONE_WAY_LABEL).freeze if one_way?
      freeze
    end

    def reversible?
      @mode == Modes::REVERSIBLE
    end

    def one_way?
      @mode == Modes::ONE_WAY
    end
    alias irreversible? one_way?

    # @return [String] same length, same alphabet and same letter case as the input
    def encrypt(plaintext, tweak = '')
      digits, upcase = string_to_numerals(plaintext)
      numerals_to_string(encrypt_numerals(digits, tweak), upcase)
    end

    def decrypt(ciphertext, tweak = '')
      ensure_reversible!
      digits, upcase = string_to_numerals(ciphertext)
      numerals_to_string(decrypt_numerals(digits, tweak), upcase)
    end

    # Works for any radix up to 65536 without an alphabet.
    # @param numerals [Array<Integer>] each in 0...radix
    def encrypt_numerals(numerals, tweak = '')
      transform(numerals, tweak, @radix, :encrypt)
    end

    def decrypt_numerals(numerals, tweak = '')
      ensure_reversible!
      transform(numerals, tweak, @radix, :decrypt)
    end

    # FF1 over the UTF-8 bytes (radix 256), returned as strict Base64. Deterministic,
    # unauthenticated and not format preserving; for free text in Rails prefer ActiveRecord::Encryption.
    def encrypt_text(text, tweak = '')
      raise FF1::Error, 'Text cannot be nil' if text.nil?
      raise FF1::Error, 'Text cannot be empty' if text.empty?

      bytes = to_utf8(text).bytes << TEXT_PAD_BYTE
      bytes.fill(0, bytes.length...TEXT_MIN_BYTES)
      [transform(bytes, tweak, TEXT_RADIX, :encrypt).pack('C*')].pack('m0')
    end

    def decrypt_text(encrypted_text, tweak = '')
      ensure_reversible!
      raise FF1::Error, 'Encrypted text cannot be nil' if encrypted_text.nil?
      raise FF1::Error, 'Encrypted text cannot be empty' if encrypted_text.empty?

      bytes = transform(decode_base64(encrypted_text).bytes, tweak, TEXT_RADIX, :decrypt)
      text = strip_text_padding(bytes).pack('C*').force_encoding(Encoding::UTF_8)
      raise FF1::Error, 'Decrypted text is not valid UTF-8' unless text.valid_encoding?

      text
    end

    # Per-call state of one FF1 run: the AES instance and the round-independent blocks.
    class RoundContext
      def initialize(key, radix, tweak, n, u, v)
        @aes = OpenSSL::Cipher.new("aes-#{key.bytesize * 8}-ecb").encrypt
        @aes.key = key
        @aes.padding = 0
        @tweak = tweak
        @b = (((radix**v) - 1).bit_length + 7) / 8
        @d = (4 * ((@b + 3) / 4)) + 4
        @p = [1, 2, 1].pack('C3') + [radix].pack('N')[1, 3] + [10, u % 256, n, tweak.bytesize].pack('CCNN')
        @zero_pad = "\x00".b * ((-tweak.bytesize - @b - 1) % 16)
      end

      # y = NUM(S) for round i, where S is R extended to d bytes (steps 6.i to 6.iv)
      def y(round, half)
        q = @tweak + @zero_pad + [round].pack('C') + int_to_bytes(half, @b)
        r = prf(@p + q)
        s = r.dup
        (1...((@d + 15) / 16)).each { |j| s << @aes.update(xor_counter(r, j)) }
        s[0, @d].unpack1('H*').to_i(16)
      end

      private

      def prf(data)
        data.bytes.each_slice(16).reduce("\x00".b * 16) do |chain, block|
          @aes.update(chain.bytes.zip(block).map { |left, right| left ^ right }.pack('C*'))
        end
      end

      def xor_counter(block, counter)
        block[0, 8] + [block[8, 8].unpack1('Q>') ^ counter].pack('Q>')
      end

      def int_to_bytes(value, length)
        return ''.b if length.zero?

        [value.to_s(16).rjust(length * 2, '0')].pack('H*')
      end
    end
    private_constant :RoundContext

    private

    def transform(numerals, tweak, radix, direction)
      validate_numerals(numerals, radix)
      tweak = validate_tweak(tweak)
      return one_way_hash(numerals, tweak, radix) if one_way?

      direction == :encrypt ? ff1_encrypt(numerals, tweak, radix) : ff1_decrypt(numerals, tweak, radix)
    end

    # SP 800-38G Algorithm 7
    def ff1_encrypt(x, tweak, radix)
      n = x.length
      u = n / 2
      v = n - u
      a = x[0, u]
      b = x[u, v]
      round = RoundContext.new(@key, radix, tweak, n, u, v)

      ROUNDS.times do |i|
        m = i.even? ? u : v
        c = (numerals_to_int(a, radix) + round.y(i, numerals_to_int(b, radix))) % (radix**m)
        a = b
        b = int_to_numerals(c, radix, m)
      end
      a + b
    end

    # SP 800-38G Algorithm 8
    def ff1_decrypt(x, tweak, radix)
      n = x.length
      u = n / 2
      v = n - u
      a = x[0, u]
      b = x[u, v]
      round = RoundContext.new(@key, radix, tweak, n, u, v)

      (ROUNDS - 1).downto(0) do |i|
        m = i.even? ? u : v
        c = (numerals_to_int(b, radix) - round.y(i, numerals_to_int(a, radix))) % (radix**m)
        b = a
        a = int_to_numerals(c, radix, m)
      end
      a + b
    end

    # HMAC-SHA256 in counter mode, reduced modulo radix**n with 128 spare bits so the bias is negligible.
    def one_way_hash(numerals, tweak, radix)
      n = numerals.length
      domain = radix**n
      length = (((domain - 1).bit_length + 7) / 8) + 16
      message = [radix, n, tweak.bytesize].pack('NNN') + tweak + numerals.pack('N*')
      stream = ''.b
      counter = 0
      while stream.bytesize < length
        stream << OpenSSL::HMAC.digest('SHA256', @one_way_key, [counter].pack('N') + message)
        counter += 1
      end
      int_to_numerals(stream[0, length].unpack1('H*').to_i(16) % domain, radix, n)
    end

    def string_to_numerals(input)
      raise FF1::Error, 'Input cannot be nil' if input.nil?
      raise FF1::Error, 'Input must be a String' unless input.is_a?(String)
      raise FF1::Error, "Radix #{@radix} needs an alphabet: for string input, or use encrypt_numerals" unless @alphabet

      upcase = output_upcase?(input)
      lookup = uses_default_alphabet? ? input.downcase : input
      digits = lookup.each_char.map do |char|
        @alphabet_index.fetch(char) { raise FF1::Error, "Invalid character #{char.inspect} for radix #{@radix}" }
      end
      [digits, upcase]
    end

    def numerals_to_string(numerals, upcase)
      text = numerals.map { |digit| @alphabet[digit] }.join
      upcase ? text.upcase : text
    end

    # :auto cannot see a case in input without letters, such as all-digit ciphertext, and falls back to lowercase.
    def output_upcase?(input)
      return false unless uses_default_alphabet?
      return @letter_case == :upper unless @letter_case == :auto

      upcase = input.match?(/[A-Z]/)
      raise FF1::Error, 'Input mixes upper and lower case letters' if upcase && input.match?(/[a-z]/)

      upcase
    end

    def validate_letter_case(letter_case)
      unless LETTER_CASES.include?(letter_case)
        raise FF1::Error, "letter_case must be one of #{LETTER_CASES.map(&:inspect).join(', ')}"
      end
      if letter_case != :auto && !uses_default_alphabet?
        raise FF1::Error, 'letter_case only applies to the default alphabet; put the case in alphabet: instead'
      end

      letter_case
    end

    def uses_default_alphabet?
      @alphabet == DEFAULT_ALPHABET[0, @radix]
    end

    def build_alphabet(alphabet)
      if alphabet.nil?
        return @radix <= DEFAULT_ALPHABET.length ? DEFAULT_ALPHABET[0, @radix].freeze : nil
      end

      alphabet = String(alphabet)
      unless alphabet.length == @radix && alphabet.chars.uniq.length == @radix
        raise FF1::Error, "Alphabet must have exactly #{@radix} distinct characters"
      end

      alphabet.dup.freeze
    end

    def ensure_reversible!
      raise FF1::Error, 'Cannot decrypt in one-way mode' if one_way?
    end

    def validate_key(key)
      raise FF1::Error, 'Key must be a String' unless key.is_a?(String)
      raise FF1::Error, 'Invalid key length - must be 16, 24, or 32 bytes' unless KEY_SIZES.include?(key.bytesize)

      key.b.freeze
    end

    def validate_radix(radix)
      return radix if radix.is_a?(Integer) && (MIN_RADIX..MAX_RADIX).cover?(radix)

      raise FF1::Error, "Invalid radix - must be between #{MIN_RADIX} and #{MAX_RADIX}"
    end

    def validate_tweak(tweak)
      raise FF1::Error, 'Tweak must be a String' unless tweak.is_a?(String)
      raise FF1::Error, 'Tweak is too long' if tweak.bytesize >= MAX_LENGTH

      tweak.b
    end

    def validate_numerals(numerals, radix)
      raise FF1::Error, 'Numerals must be an Array' unless numerals.is_a?(Array)
      raise FF1::Error, "Input length must be at least #{MIN_LENGTH}" if numerals.length < MIN_LENGTH
      raise FF1::Error, "Input length must be at most #{MAX_LENGTH}" if numerals.length > MAX_LENGTH
      if radix**numerals.length < MIN_DOMAIN_SIZE
        raise FF1::Error, "Domain size too small: #{radix}**#{numerals.length} < #{MIN_DOMAIN_SIZE}, use a longer input"
      end
      return if numerals.all? { |digit| digit.is_a?(Integer) && digit >= 0 && digit < radix }

      raise FF1::Error, "Every numeral must be an Integer in 0...#{radix}"
    end

    def numerals_to_int(numerals, radix)
      numerals.reduce(0) { |acc, digit| (acc * radix) + digit }
    end

    def int_to_numerals(value, radix, length)
      digits = Array.new(length, 0)
      (length - 1).downto(0) do |i|
        value, digits[i] = value.divmod(radix)
      end
      digits
    end

    def to_utf8(text)
      utf8 = text.encoding == Encoding::BINARY ? text.dup.force_encoding(Encoding::UTF_8) : text.encode(Encoding::UTF_8)
      raise FF1::Error, 'Text must be valid UTF-8' unless utf8.valid_encoding?

      utf8
    rescue EncodingError => e
      raise FF1::Error, "Text cannot be converted to UTF-8: #{e.message}"
    end

    def decode_base64(text)
      text.unpack1('m0')
    rescue ArgumentError => e
      raise FF1::Error, "Invalid base64 encrypted text: #{e.message}"
    end

    def strip_text_padding(bytes)
      marker = bytes.rindex { |byte| byte != 0 }
      raise FF1::Error, 'Invalid text padding' unless marker && bytes[marker] == TEXT_PAD_BYTE

      bytes[0, marker]
    end
  end
end
