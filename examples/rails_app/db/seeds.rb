# frozen_string_literal: true

Customer.delete_all
customer = Customer.create!(
  card_number: '4111111111111111',
  iban: 'DE89370400440532013000'
)

puts "Seeded customer #{customer.id}"
puts "  card_number (read back): #{customer.card_number}"
puts "  iban (read back):        #{customer.iban}"
puts '  card_number (stored):    ' \
     "#{customer.read_attribute_before_type_cast(:card_number)}"
puts '  iban (stored):           ' \
     "#{customer.read_attribute_before_type_cast(:iban)}"
