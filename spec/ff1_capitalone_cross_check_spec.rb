# frozen_string_literal: true

require 'spec_helper'
require 'json'

# 600 random cases from capitalone/fpe, an independent Go FF1 implementation.
# Regenerate with spec/fixtures/generators/capitalone_ff1 (go run . > ../../ff1_capitalone_vectors.json).
RSpec.describe 'FF1 cross-check against capitalone/fpe' do
  fixture = JSON.parse(File.read(File.join(__dir__, 'fixtures', 'ff1_capitalone_vectors.json')))
  to_numerals = ->(s) { s.chars.map { |c| c.to_i(36) } }

  fixture['vectors'].group_by { |v| [v['key'].length / 2 * 8, v['radix']] }.each do |(bits, radix), vectors|
    it "matches #{vectors.size} cases for AES-#{bits}, radix #{radix}" do
      vectors.each_with_index do |v, i|
        cipher = FF1::Cipher.new([v['key']].pack('H*'), radix)
        tweak = [v['tweak']].pack('H*')
        plain = to_numerals.call(v['plaintext'])
        expected = to_numerals.call(v['ciphertext'])

        expect(cipher.encrypt_numerals(plain, tweak)).to eq(expected), "encrypt case #{i}"
        expect(cipher.decrypt_numerals(expected, tweak)).to eq(plain), "decrypt case #{i}"
      end
    end
  end

  it 'covers every key size and radix in the fixture' do
    expect(fixture['vectors'].size).to eq(600)
    expect(fixture['vectors'].map { |v| v['radix'] }.uniq.sort).to eq([2, 7, 8, 10, 16, 23, 26, 36])
  end
end
