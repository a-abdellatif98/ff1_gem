# frozen_string_literal: true

require 'openssl'

module FF1
  # FF3-1 format-preserving encryption as specified in the initial public draft of
  # NIST SP 800-38G Revision 1. The second public draft drops FF3-1,
  # so use it to read and write data shared with FF3-1 systems, and FF1::Cipher for new data.
  # Instances are immutable and safe to share across threads.
  #
  # @example Digits
  #   cipher = FF1::FF31Cipher.new(key, 10)
  #   tweak = "\x00\x01\x02\x03\x04\x05\x06" # exactly 7 bytes
  #   token = cipher.encrypt('4111111111111111', tweak)
  #   cipher.decrypt(token, tweak) # => "4111111111111111"
  class FF31Cipher
    include NumeralString
    include HiddenKeys

    ROUNDS = 8
    TWEAK_BYTES = 7
    ZERO_TWEAK = ("\x00" * TWEAK_BYTES).b.freeze
    # FF3-1 packs NUM(REV(B)) into 12 bytes, so each half must stay below 2**96.
    HALF_LIMIT = 2**96

    # @param key [String] AES key, 16, 24 or 32 bytes
    # @param radix [Integer] 2..65536
    # @param alphabet [String, nil] one character per numeral, required for string input when radix > 36
    # @param letter_case [Symbol] :auto copies the input's case, :lower or :upper fixes the output's case
    def initialize(key, radix = 10, alphabet: nil, letter_case: :auto)
      initialize_format(key, radix, alphabet, letter_case)
      @max_length = 2 * max_half_length(@radix)
      @aes_key = @key.reverse.freeze
      freeze
    end

    # Longest input for this radix: 2 * floor(log_radix(2**96)), e.g. 56 digits for radix 10.
    attr_reader :max_length

    # @param tweak [String] exactly 7 bytes (56 bits)
    # @return [String] same length, same alphabet and same letter case as the input
    def encrypt(plaintext, tweak = ZERO_TWEAK)
      digits, upcase = string_to_numerals(plaintext)
      numerals_to_string(encrypt_numerals(digits, tweak), upcase)
    end

    def decrypt(ciphertext, tweak = ZERO_TWEAK)
      digits, upcase = string_to_numerals(ciphertext)
      numerals_to_string(decrypt_numerals(digits, tweak), upcase)
    end

    # Works for any radix up to 65536 without an alphabet.
    # @param numerals [Array<Integer>] each in 0...radix
    def encrypt_numerals(numerals, tweak = ZERO_TWEAK)
      validate_numerals(numerals, @radix, @max_length)
      ff31_encrypt(numerals, validate_tweak(tweak))
    end

    def decrypt_numerals(numerals, tweak = ZERO_TWEAK)
      validate_numerals(numerals, @radix, @max_length)
      ff31_decrypt(numerals, validate_tweak(tweak))
    end

    private

    def inspected_attributes
      %i[radix letter_case]
    end

    # FF3-1.Encrypt
    def ff31_encrypt(x, tweak)
      n = x.length
      u = (n + 1) / 2
      v = n - u
      a = x[0, u]
      b = x[u, v]
      tweak_left, tweak_right = split_tweak(tweak)
      aes = build_aes

      ROUNDS.times do |i|
        m, w = i.even? ? [u, tweak_right] : [v, tweak_left]
        c = (rev_num(a) + round_value(aes, w, i, rev_num(b))) % (@radix**m)
        a = b
        b = rev_str(c, m)
      end
      a + b
    end

    # FF3-1.Decrypt
    def ff31_decrypt(x, tweak)
      n = x.length
      u = (n + 1) / 2
      v = n - u
      a = x[0, u]
      b = x[u, v]
      tweak_left, tweak_right = split_tweak(tweak)
      aes = build_aes

      (ROUNDS - 1).downto(0) do |i|
        m, w = i.even? ? [u, tweak_right] : [v, tweak_left]
        c = (rev_num(b) - round_value(aes, w, i, rev_num(a))) % (@radix**m)
        b = a
        a = rev_str(c, m)
      end
      a + b
    end

    # T_L = T[0..27] || 0^4 and T_R = T[32..55] || T[28..31] || 0^4
    def split_tweak(tweak)
      middle = tweak.getbyte(3)
      [tweak[0, 3] + (middle & 0xF0).chr, tweak[4, 3] + ((middle & 0x0F) << 4).chr]
    end

    # y = NUM(REVB(CIPH_REVB(K)(REVB(P)))) with P = (W xor [i]^4) || [NUM_radix(REV(B))]^12
    def round_value(aes, w, round, half)
      block = w[0, 3] + (w.getbyte(3) ^ round).chr + [half.to_s(16).rjust(24, '0')].pack('H*')
      aes.update(block.reverse).reverse.unpack1('H*').to_i(16)
    end

    def build_aes
      aes = OpenSSL::Cipher.new("aes-#{@aes_key.bytesize * 8}-ecb").encrypt
      aes.key = @aes_key
      aes.padding = 0
      aes
    end

    def rev_num(numerals)
      numerals_to_int(numerals.reverse, @radix)
    end

    def rev_str(value, length)
      int_to_numerals(value, @radix, length).reverse
    end

    def max_half_length(radix)
      length = 0
      length += 1 while radix**(length + 1) <= HALF_LIMIT
      length
    end

    def validate_tweak(tweak)
      raise FF1::Error, 'Tweak must be a String' unless tweak.is_a?(String)
      raise FF1::Error, "FF3-1 tweak must be exactly #{TWEAK_BYTES} bytes (56 bits)" unless tweak.bytesize == TWEAK_BYTES

      tweak.b
    end
  end
end
