# frozen_string_literal: true

require 'openssl'

module FF1
  module Legacy
    # Decrypt-only copy of the ff1 1.x algorithm, kept so data written by 1.x can be
    # read once and re-encrypted with FF1::Cipher. 1.x was not NIST FF1 and its text
    # mode leaked plaintext, so never use this to encrypt.
    #
    #   require 'ff1/legacy/v1_cipher'
    #   plaintext = FF1::Legacy::V1Cipher.new(key, 10).decrypt(old_value, tweak)
    class V1Cipher
      include HiddenKeys

      ROUNDS = 10
      TEXT_RADIX = 256

      def initialize(key, radix = 10)
        raise FF1::Error, 'Invalid key length - must be 16, 24, or 32 bytes' unless [16, 24, 32].include?(key.bytesize)
        raise FF1::Error, 'Invalid radix - must be between 2 and 65536' unless (2..65_536).cover?(radix)

        @key = key.b.freeze
        @radix = radix
        freeze
      end

      def decrypt(ciphertext, tweak = '')
        validate_input(ciphertext)
        decrypt_with_radix(ciphertext, tweak, @radix)
      end

      def decrypt_text(encrypted_text, tweak = '')
        validate_input(encrypted_text)
        begin
          encrypted_bytes = encrypted_text.unpack1('m0')
        rescue ArgumentError => e
          raise FF1::Error, "Invalid base64 encrypted text: #{e.message}"
        end

        decrypt_with_radix(encrypted_bytes, tweak, TEXT_RADIX).sub(/\x00+\z/, '').force_encoding('UTF-8')
      end

      private

      def inspected_attributes
        %i[radix]
      end

      def validate_input(input)
        raise FF1::Error, 'Input cannot be nil' if input.nil?
        raise FF1::Error, 'Input length must be at least 2' if input.length < 2
      end

      def decrypt_with_radix(ciphertext, tweak, radix)
        x = ciphertext.chars.map { |char| char_to_digit(char, radix) }
        n = x.length
        raise FF1::Error, "Domain size too small (#{radix**n} < 100)" if radix**n < 100

        u = n / 2
        v = n - u
        a = x[0...u]
        b = x[u..]

        (ROUNDS - 1).downto(0) do |i|
          u, v = v, u
          a, b = b, a
          y_int = to_integer(round_function(i, b, tweak, radix)) % (radix**u)
          a = to_numerals((numerals_to_integer(a, radix) - y_int) % (radix**u), radix, u)
        end

        (a + b).map { |digit| digit_to_char(digit, radix) }.join
      end

      def round_function(round, b, tweak, radix)
        p = "\u0001\u0002\u0001#{[radix].pack('N')[1..]}"
        p += [0x0a].pack('C')
        p += [b.length].pack('C')
        p += [tweak.bytesize].pack('N')
        p = p.ljust(16, "\x00")

        q = tweak.dup
        b.each { |digit| q += [digit].pack('C') }
        q += [round].pack('C')
        q += "\x00" while q.bytesize % 16 != 0

        cbc_mac(p + q)
      end

      def cbc_mac(data)
        data += "\x00" while data.bytesize % 16 != 0
        result = "\x00" * 16
        (data.bytesize / 16).times do |i|
          block = data[i * 16, 16]
          xored = 16.times.map { |j| block.getbyte(j) ^ result.getbyte(j) }.pack('C*')
          aes = OpenSSL::Cipher.new("AES-#{@key.bytesize * 8}-ECB").encrypt
          aes.key = @key
          aes.padding = 0
          result = aes.update(xored) + aes.final
        end
        result
      end

      def char_to_digit(char, radix)
        case radix
        when 2..10
          digit = char.to_i
          return digit if digit < radix && char.match?(/\d/)
        when 11..36
          return char.to_i if char.match?(/\d/)
          return char.ord - 'A'.ord + 10 if char.match?(/[A-Z]/)
          return char.ord - 'a'.ord + 10 if char.match?(/[a-z]/)
        when TEXT_RADIX
          return char.ord
        else
          return char.ord if char.ord < radix
        end
        raise FF1::Error, "Invalid character '#{char}' for radix #{radix}"
      end

      def digit_to_char(digit, radix)
        return digit.to_s if radix <= 10
        return (digit < 10 ? digit.to_s : (digit - 10 + 'A'.ord).chr) if radix <= 36

        digit.chr
      end

      def numerals_to_integer(array, radix)
        array.reduce(0) { |acc, digit| acc * radix + digit }
      end

      def to_numerals(int, radix, length)
        digits = []
        length.times do
          int, digit = int.divmod(radix)
          digits.unshift(digit)
        end
        digits
      end

      def to_integer(bytes)
        bytes.each_byte.reduce(0) { |acc, byte| (acc << 8) + byte }
      end
    end
  end
end
