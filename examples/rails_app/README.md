# Example Rails app

A minimal Rails 8 app with one model that encrypts a card number and an IBAN with ff1. It is the worked example behind the "Why ff1" section of the [top-level README](../../README.md#why-ff1). CI does not run this app.

Requires Ruby 3.2 or newer (the ff1 gem requirement; Rails 8 needs the same).

## Run it

From a fresh clone of the ff1 repository:

```bash
cd examples/rails_app
bin/setup
bin/rails runner 'p Customer.first'
```

`bin/setup` installs the gems, creates and migrates the SQLite database, and seeds one customer. The runner command above loads that customer in a new process.

## The model

`app/models/customer.rb`:

```ruby
class Customer < ApplicationRecord
  include FF1::ActiveRecord

  ff1_encrypt :card_number, radix: 10
  ff1_encrypt :iban, radix: 36, letter_case: :upper
end
```

`db/seeds.rb` creates the customer with a card number and an IBAN as plaintext:

```ruby
Customer.create!(
  card_number: '4111111111111111',
  iban: 'DE89370400440532013000'
)
```

## What is stored in the database

The columns keep their original shape and length, so the stored values are still 16 digits and 22 uppercase letters and digits:

```
card_number  "0093014923946933"        16 digits
iban         "NU7JCKG68J0J1LP4K6MUEU"  22 uppercase letters and digits
```

These exact values come from the fixed development key in `config/initializers/ff1.rb`, so the same seed produces the same stored values on every run. Reading the raw table shows them:

```bash
bin/rails runner 'p Customer.connection.select_one("SELECT card_number, iban FROM customers").to_h'
# => {"card_number"=>"0093014923946933", "iban"=>"NU7JCKG68J0J1LP4K6MUEU"}
```

`p Customer.first` prints those stored values, because `inspect` shows the underlying attribute values:

```
#<Customer id: 1, card_number: "0093014923946933", iban: "NU7JCKG68J0J1LP4K6MUEU", ...>
```

Reading the attributes decrypts them:

```bash
bin/rails runner 'c = Customer.first; p [c.card_number, c.iban]'
# => ["4111111111111111", "DE89370400440532013000"]
```

## The key

`config/initializers/ff1.rb` reads `FF1_KEY` from the environment. When it is not set and the app runs in development or test, it falls back to a fixed 32 byte key that exists only so this example works from a fresh clone. That key is public, so never use it anywhere else. In a real application, set `FF1_KEY` to 32 random bytes, for example from Rails credentials.

Check digits such as the card Luhn check and the IBAN checksum do not survive encryption, so validate them before saving, as noted in the top-level README.
