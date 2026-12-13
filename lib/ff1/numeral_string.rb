# frozen_string_literal: true

module FF1
  # Key, radix, alphabet and letter-case handling shared by FF1::Cipher and FF1::FF31Cipher.
  module NumeralString
    MIN_RADIX = 2
    MAX_RADIX = 65_536
    MIN_LENGTH = 2
    # SP 800-38G requires radix**minlen >= 100; the Revision 1 drafts raise it to one million.
    MIN_DOMAIN_SIZE = 1_000_000
    KEY_SIZES = [16, 24, 32].freeze
    DEFAULT_ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyz'
    LETTER_CASES = %i[auto lower upper].freeze

    attr_reader :radix, :alphabet, :letter_case

    private

    def initialize_format(key, radix, alphabet, letter_case)
      @key = validate_key(key)
      @radix = validate_radix(radix)
      @alphabet = build_alphabet(alphabet)
      @letter_case = validate_letter_case(letter_case)
      @alphabet_index = @alphabet&.each_char&.with_index&.to_h&.freeze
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

    def validate_key(key)
      raise FF1::Error, 'Key must be a String' unless key.is_a?(String)
      raise FF1::Error, 'Invalid key length - must be 16, 24, or 32 bytes' unless KEY_SIZES.include?(key.bytesize)

      key.b.freeze
    end

    def validate_radix(radix)
      return radix if radix.is_a?(Integer) && (MIN_RADIX..MAX_RADIX).cover?(radix)

      raise FF1::Error, "Invalid radix - must be between #{MIN_RADIX} and #{MAX_RADIX}"
    end

    def validate_numerals(numerals, radix, max_length)
      raise FF1::Error, 'Numerals must be an Array' unless numerals.is_a?(Array)
      raise FF1::Error, "Input length must be at least #{MIN_LENGTH}" if numerals.length < MIN_LENGTH
      raise FF1::Error, "Input length must be at most #{max_length}" if numerals.length > max_length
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
  end
end
