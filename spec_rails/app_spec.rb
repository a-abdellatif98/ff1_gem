# frozen_string_literal: true

require_relative 'spec_helper'

RSpec.describe 'ff1 in a Rails application' do
  let(:card) { '4111111111111111' }

  def stored(record, column)
    record.read_attribute_before_type_cast(column)
  end

  it 'boots with the generated initializer and its development key' do
    expect(File).to exist(File.join(APP_ROOT, 'config', 'initializers', 'ff1.rb'))
    expect(FF1::ActiveRecord.configuration.global_key.bytesize).to eq(32)
  end

  describe 'FF1::Encryptor with encrypts' do
    it 'encrypts with the deterministic key from the app config' do
      customer = Customer.create!(card_number: card)
      secret = ActiveRecord::Encryption::DeterministicKeyProvider.new('d' * 32).encryption_key.secret

      expect(stored(customer, :card_number)).to eq(FF1::Cipher.new(secret, 10).encrypt(card, 'customers.card_number'))
      expect(Customer.find(customer.id).card_number).to eq(card)
    end

    it 'keeps Rails’ own encryption working on other columns of the same model' do
      customer = Customer.create!(card_number: card, notes: 'call after 5pm')

      expect(stored(customer, :notes)).to start_with('{"p":')
      expect(Customer.find(customer.id).notes).to eq('call after 5pm')
    end

    it 'supports queries with extend_queries on' do
      first = Customer.create!(card_number: card, iban: 'DE89370400440532013000')
      second = Customer.create!(card_number: '5500000000000004')

      expect(Customer.where(card_number: [card, '5500000000000004']).order(:id)).to eq([first, second])
      expect(Customer.find_by(iban: 'DE89370400440532013000')).to eq(first)
      expect(Customer.exists?(card_number: '4000000000000002')).to be(false)
    end

    it 'runs uniqueness validations against the plaintext' do
      Customer.create!(card_number: card)

      duplicate = Customer.new(card_number: card)
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:card_number]).to include('has already been taken')
    end

    it 'filters encrypted attributes from inspect' do
      expect(Customer.new(card_number: card).inspect).not_to include(card)
    end

    it 'turns an unsupported value into an encryption error' do
      expect { Customer.create!(card_number: '123') }.to raise_error(ActiveRecord::Encryption::Errors::Encryption)
    end
  end

  describe 'ff1_encrypt' do
    it 'round-trips with the key from the generated initializer' do
      account = Account.create!(account_number: '12345678', email: 'jane@example.com')

      expect(stored(account, :account_number)).to match(/\A\d{8}\z/)
      expect(stored(account, :account_number)).not_to eq('12345678')
      reloaded = Account.find(account.id)
      expect(reloaded.account_number).to eq('12345678')
      expect(reloaded.email).to eq('jane@example.com')
    end

    it 'soft deletes by hashing the encrypted columns' do
      account = Account.create!(account_number: '12345678', email: 'jane@example.com')
      account.destroy

      reloaded = Account.ff1_all.find(account.id)
      expect(reloaded.ff1_deleted?).to be(true)
      expect(reloaded.account_number).to eq('[ENCRYPTED]')
    end
  end
end
