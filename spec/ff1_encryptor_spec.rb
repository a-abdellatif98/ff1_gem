# frozen_string_literal: true

require 'spec_helper'

begin
  require 'active_record'
  require 'sqlite3'
  FF1.load_active_record_integration!
rescue LoadError => e
  puts "Skipping FF1::Encryptor tests: #{e.message}"
  return
end

ActiveRecord::Encryption.configure(
  primary_key: 'p' * 32,
  deterministic_key: 'd' * 32,
  key_derivation_salt: 's' * 32
)

class EncryptorRecord < ActiveRecord::Base
  self.abstract_class = true
  establish_connection(adapter: 'sqlite3', database: ':memory:')
end

EncryptorRecord.connection.create_table :customers do |t|
  t.string :card_number
  t.string :iban
  t.string :phone
  t.string :plain_card
end

class Customer < EncryptorRecord
  encrypts :card_number, deterministic: true,
                         encryptor: FF1::Encryptor.new(radix: 10, tweak: 'customers.card_number')
  encrypts :iban, deterministic: true,
                  encryptor: FF1::Encryptor.new(radix: 36, letter_case: :upper, tweak: 'customers.iban')
  encrypts :phone, encryptor: FF1::Encryptor.new(radix: 10, tweak: 'customers.phone')
end

RSpec.describe FF1::Encryptor do
  let(:card) { '4111111111111111' }

  before { Customer.delete_all }

  def stored(record, column)
    record.read_attribute_before_type_cast(column)
  end

  it 'stores format-preserving ciphertext and reads back the plaintext' do
    customer = Customer.create!(card_number: card, iban: 'DE89370400440532013000', phone: '201001234567')
    stored_card = stored(customer, :card_number)

    expect(stored_card).to match(/\A\d{16}\z/)
    expect(stored_card).not_to eq(card)
    expect(stored(customer, :iban)).to match(/\A[0-9A-Z]{22}\z/)
    expect(stored(customer, :phone)).to match(/\A\d{12}\z/)

    reloaded = Customer.find(customer.id)
    expect(reloaded.card_number).to eq(card)
    expect(reloaded.iban).to eq('DE89370400440532013000')
    expect(reloaded.phone).to eq('201001234567')
  end

  it 'uses the deterministic key when deterministic: true' do
    customer = Customer.create!(card_number: card)
    secret = ActiveRecord::Encryption::DeterministicKeyProvider.new('d' * 32).encryption_key.secret
    expected = FF1::Cipher.new(secret, 10).encrypt(card, 'customers.card_number')

    expect(stored(customer, :card_number)).to eq(expected)
  end

  it 'gives different ciphertext for the same value in columns with different tweaks' do
    customer = Customer.create!(card_number: '201001234567', phone: '201001234567')

    expect(stored(customer, :card_number)).not_to eq(stored(customer, :phone))
  end

  it 'finds records by plaintext' do
    customer = Customer.create!(card_number: card, phone: '201001234567')
    Customer.create!(card_number: '5500000000000004')

    expect(Customer.where(card_number: card).to_a).to eq([customer])
    expect(Customer.find_by(phone: '201001234567')).to eq(customer)
  end

  it 'keeps round trips correct for random values' do
    rng = Random.new(Integer(ENV.fetch('FF1_SEED', Random.new_seed)))
    20.times do
      value = Array.new(rng.rand(6..19)) { rng.rand(10) }.join
      expect(Customer.find(Customer.create!(card_number: value).id).card_number).to eq(value)
    end
  end

  it 'raises an encryption error for values the format cannot hold' do
    expect { Customer.create!(card_number: '12345') }
      .to raise_error(ActiveRecord::Encryption::Errors::Encryption, /Domain size too small/)
    expect { Customer.create!(card_number: '4111-1111') }
      .to raise_error(ActiveRecord::Encryption::Errors::Encryption)
  end

  it 'reports encrypted? by format only' do
    customer = Customer.create!(card_number: card)

    expect(customer.encrypted_attribute?(:card_number)).to be(true)
    expect(described_class.new(radix: 10).encrypted?('not digits')).to be(false)
    expect(described_class.new(radix: 10).encrypted?(nil)).to be(false)
  end

  it 'encrypts existing plaintext when the value is assigned again' do
    Customer.connection.execute("INSERT INTO customers (card_number) VALUES ('#{card}')")
    customer = Customer.last
    customer.card_number = customer.card_number_before_type_cast
    customer.save!

    expect(stored(customer.reload, :card_number)).not_to eq(card)
    expect(customer.card_number).to eq(card)
  end

  it 'rejects key providers with more than one key' do
    provider = ActiveRecord::Encryption::DerivedSecretKeyProvider.new(%w[old_password new_password])
    encryptor = described_class.new(radix: 10)

    expect { encryptor.encrypt(card, key_provider: provider) }
      .to raise_error(ActiveRecord::Encryption::Errors::Configuration, /exactly one key/)
  end

  it 'rejects envelope encryption' do
    encryptor = described_class.new(radix: 10)
    provider = ActiveRecord::Encryption::EnvelopeEncryptionKeyProvider.new

    expect { encryptor.encrypt(card, key_provider: provider) }
      .to raise_error(ActiveRecord::Encryption::Errors::Configuration, /envelope/)
  end

  it 'keeps the Rails key out of inspect after use' do
    provider = ActiveRecord::Encryption::KeyProvider.new(ActiveRecord::Encryption::Key.new('0123456789abcdef'))
    encryptor = described_class.new(radix: 10, tweak: 'customers.card_number')
    encryptor.encrypt(card, key_provider: provider)

    expect(encryptor.inspect)
      .to eq('#<FF1::Encryptor radix=10 letter_case=:auto tweak="customers.card_number" (keys hidden)>')
  end

  it 'keeps the key out of to_json' do
    cipher = FF1::Cipher.new('0123456789abcdef', 10)

    expect({ cipher: cipher }.to_json).to include('(keys hidden)')
    expect({ cipher: cipher }.to_json).not_to include('0123456789abcdef')
  end

  it 'rejects an invalid radix when built' do
    expect { described_class.new(radix: 1) }.to raise_error(FF1::Error)
  end
end
