# ff1

[![Gem Version](https://img.shields.io/gem/v/ff1)](https://rubygems.org/gems/ff1)
[![CI](https://github.com/a-abdellatif98/ff1_gem/actions/workflows/gem-push.yml/badge.svg?branch=main)](https://github.com/a-abdellatif98/ff1_gem/actions/workflows/gem-push.yml)
[![Ruby](https://img.shields.io/badge/ruby-3.2%20to%204.0-CC342D)](#installation)
[![Rails](https://img.shields.io/badge/rails-7.1%20to%208.1-D30001)](#installation)
[![NIST FF1 vectors](https://img.shields.io/badge/NIST%20FF1%20vectors-9%2F9%20pass-2ea44f)](#development)
[![NIST FF3-1 vectors](https://img.shields.io/badge/NIST%20FF3--1%20vectors-450%2F450%20pass-2ea44f)](#development)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![SkillShield](https://skillshield.io/api/v1/badge/0d63fa59b4b42b70.svg)](https://skillshield.io/report/0d63fa59b4b42b70)

FF1 format-preserving encryption for Ruby, as specified in [NIST SP 800-38G](https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-38G.pdf), with an optional ActiveRecord integration. It also implements [FF3-1](#ff3-1) for systems that already use it.

Format-preserving encryption turns a 16-digit card number into another 16-digit number, or a hex ID into another hex ID of the same length. Existing columns, validations and downstream systems keep working.

> **Upgrading from 1.x:** versions 1.0.0 to 1.2.12 did not implement FF1 correctly, and their `encrypt_text` left most of a long text readable. Please upgrade to 2.0 and re-encrypt existing data. See [Upgrading from 1.x](#upgrading-from-1x).

## Review status

**No independent cryptographer or security firm has reviewed this gem, and its author is not a cryptographer.** A request for review is open in [issue #21](https://github.com/a-abdellatif98/ff1_gem/issues/21).

Every CI run checks FF1 against:

- **NIST:** all nine FF1 sample vectors, at radix 10 and 36.
- **Another implementation:** 600 random cases from [Capital One's Go library](https://github.com/capitalone/fpe), at eight radixes from 2 to 36, encrypted and decrypted.
- **Itself:** thousands of random round trips. These only show that decryption undoes encryption, so a wrong cipher can pass them too.

Matching outputs show that the FF1 core follows the spec for the inputs tested. They are not a NIST validation or certification, and they do not show that the code is free of side channels or that FF1 suits your data. FF1 above radix 36, text mode, one-way mode and the ActiveRecord integration are covered only by the gem's own tests.

Before you use it:

- **Real customer or card data:** have someone qualified in cryptography review the gem and how you use it first.
- **No fixed format to keep:** use [ActiveRecord::Encryption](https://guides.rubyonrails.org/active_record_encryption.html) or another authenticated cipher instead.
- **Hiding equal values or detecting tampering:** use something else. Under the same key and tweak, equal inputs give equal outputs, and changed ciphertext decrypts without an error.

The [security policy](SECURITY.md) lists the known limits and how to report a problem.

## Why ff1

Use it when an encrypted value has to look like the original: a card number column that must stay 16 digits, a phone column with a length check, or a staging copy of production where every ID must stay valid in shape.

```ruby
class Customer < ApplicationRecord
  include FF1::ActiveRecord

  ff1_encrypt :card_number, :phone, radix: 10
  ff1_encrypt :iban, radix: 36, letter_case: :upper
end

Customer.create!(card_number: '4111111111111111', phone: '201001234567', iban: 'DE89370400440532013000')
# Stored in the database (random key):
#   card_number  "3101323517270850"        16 digits
#   phone        "374633632432"            12 digits
#   iban         "UBK1DWMC6D2JBMR6MT0XHP"  22 uppercase letters and digits
```

Column types, database length checks and systems that read the raw table keep working. Check digits such as Luhn or the IBAN checksum do not survive encryption, so validate those before saving.

## Installation

```ruby
gem 'ff1', '~> 2.3'
```

Requires Ruby 3.2 or newer and is tested up to Ruby 4.0. The ActiveRecord integration supports Rails 7.1 to 8.1.

## Usage

```ruby
require 'ff1'

key = SecureRandom.bytes(32) # AES-128, -192 or -256: 16, 24 or 32 bytes

cipher = FF1::Cipher.new(key, 10)
token = cipher.encrypt('4111111111111111', 'card')  # => 16 digits
cipher.decrypt(token, 'card')                        # => "4111111111111111"
```

The second argument is the **tweak**: public context such as a table and column name. The same plaintext encrypts differently under different tweaks, and decryption needs the same tweak.

Encryption is deterministic: the same key, tweak and plaintext always give the same output. That lets you look up or join on encrypted values, and it also means equal values are visible as equal.

### Alphabets and radix

| Data | Cipher |
| --- | --- |
| Digits | `FF1::Cipher.new(key, 10)` |
| Hex, keeping the input's letter case | `FF1::Cipher.new(key, 16)` |
| Hex, always uppercase | `FF1::Cipher.new(key, 16, letter_case: :upper)` |
| Lowercase or uppercase alphanumerics | `FF1::Cipher.new(key, 36)` |
| Mixed-case alphanumerics | `FF1::Cipher.new(key, 62, alphabet: [*'0'..'9', *'a'..'z', *'A'..'Z'].join)` |
| Any radix up to 65536 | `cipher.encrypt_numerals([...])` with integers in `0...radix` |

Up to radix 36 the default alphabet is `0-9` then `a-z`. Above 36, pass an `alphabet:` or use the numerals API.

By default (`letter_case: :auto`) input may be all lowercase or all uppercase, and the output copies that case. A value with no letters, such as `84290115`, has no case to copy, so it comes back lowercase. If your data is always uppercase, pass `letter_case: :upper` and every output is uppercase, including decrypts of all-digit ciphertext. `letter_case: :lower` does the same for lowercase. Both accept input in either case.

### Minimum input length

FF1 needs `radix ** length >= 1_000_000`, the minimum in the SP 800-38G Revision 1 drafts. Smaller domains can be enumerated, so the gem raises `FF1::Error` for them.

| Radix | Shortest input |
| --- | --- |
| 10 | 6 digits |
| 16 | 5 characters |
| 36 | 4 characters |
| 2 | 20 bits |

### Text mode

`encrypt_text` runs FF1 over the UTF-8 bytes of any string and returns Base64:

```ruby
encrypted = cipher.encrypt_text('Jane Doe', 'users.name')
cipher.decrypt_text(encrypted, 'users.name') # => "Jane Doe"
```

Text mode is deterministic, has no integrity check and is not format preserving. For free text in Rails, [ActiveRecord::Encryption](https://guides.rubyonrails.org/active_record_encryption.html) is usually the better choice.

### One-way mode

```ruby
hasher = FF1::Cipher.new(key, 10, FF1::Modes::ONE_WAY)
hasher.encrypt('4111111111111111', 'card') # => 16 digits, cannot be decrypted
```

One-way mode is a keyed hash (HMAC-SHA256) mapped into the same format. Use it to pseudonymize values that you only need to match, never to read back. It is not:

- **Anonymization:** anyone with the key can hash guesses and compare. Phone numbers and national IDs are small enough to try every value.
- **One-to-one:** two different inputs can produce the same output. That becomes likely once the number of values nears the square root of the domain size.

In 1.x this mode was called `:irreversible`. That name still works in 2.0 and prints a deprecation warning.

### Thread safety

`FF1::Cipher` instances are frozen and keep no state between calls, so one instance can be shared across Puma or Sidekiq threads.

### FF3-1

`FF1::FF31Cipher` implements FF3-1 from the [initial public draft of SP 800-38G Revision 1](https://csrc.nist.gov/pubs/sp/800/38/g/r1/ipd), with the same string and numeral API as `FF1::Cipher`:

```ruby
cipher = FF1::FF31Cipher.new(key, 10)
tweak = ['D8E7920AFA330A'].pack('H*') # exactly 7 bytes
token = cipher.encrypt('4111111111111111', tweak)
cipher.decrypt(token, tweak) # => "4111111111111111"
```

**Use FF1 for new data.** The [second public draft of Revision 1](https://csrc.nist.gov/pubs/sp/800/38/g/r1/2pd) (February 2025) removes FF3-1 after Beyne's attack on its tweak schedule, and NIST's ACVP test server dropped FF3-1 in its December 2026 release. FF3-1 is here to read and write data shared with systems that already use it.

Limits:

- **Tweak:** exactly 7 bytes (56 bits). The default is all zeros; give each column its own tweak.
- **Length:** at least the same one million values as FF1, and at most `2 * floor(log_radix(2**96))` characters: 56 digits for radix 10, 36 for radix 36, 12 for radix 65536. `cipher.max_length` returns it.
- **Interoperability:** keys and tweaks are raw bytes, so decode hex with `[hex].pack('H*')`. The alphabet must list the numerals in the same order as the other system's, as in `alphabet: [*'0'..'9', *'A'..'Z', *'a'..'z', '+', '/'].join` for NIST's radix 64 vectors.
- **Not included:** one-way mode, text mode, `ff1_encrypt` and `FF1::Encryptor` stay FF1 only.

## ActiveRecord integration

```bash
rails generate ff1:install         # creates config/initializers/ff1.rb
rails generate ff1:install User    # adds the deleted_at column to users
rails db:migrate
```

```ruby
# config/initializers/ff1.rb
FF1::ActiveRecord.configure do |config|
  config.global_key = Rails.application.credentials.ff1_key # 32 random bytes
end

class User < ApplicationRecord
  include FF1::ActiveRecord

  ff1_encrypt :email                     # string column: text mode, Base64 in the database
  ff1_encrypt :card_number, radix: 10    # string column: 16 digits stay 16 digits
  ff1_encrypt :ssn, mode: :one_way       # stored as a one-way hash, reads as "[ENCRYPTED]"
end

user = User.create!(email: 'jane@example.com', card_number: '4111111111111111')
user.email        # => "jane@example.com"
user.card_number  # => "4111111111111111"
```

The tweak for each column is `"ModelName:column"`. Each column takes `mode:`, `key:`, `radix:`, `alphabet:` and `letter_case:`. Columns without a `mode:` use `config.default_mode`.

### Soft delete

`destroy` keeps the row, sets `deleted_at` and replaces every encrypted column with its one-way hash, so those columns read as `"[ENCRYPTED]"`. The one-way caveats above apply. Treat this as pseudonymization, and check with whoever owns data protection before calling it erasure.

```ruby
user.destroy           # soft delete
user.ff1_deleted?      # => true
user.ff1_restore       # clears deleted_at; hashed values stay hashed
user.ff1_hard_destroy! # deletes the row

User.ff1_active        # not deleted
User.ff1_deleted       # soft deleted
User.ff1_all           # both
User.ff1_purge_deleted(older_than: 2.years)
User.ff1_stats
```

### With Rails' `encrypts`

If you already use ActiveRecord::Encryption, pass `FF1::Encryptor` as the encryptor and keep Rails' keys, `encrypts` API and queries:

```ruby
class Customer < ApplicationRecord
  encrypts :card_number, deterministic: true,
                         encryptor: FF1::Encryptor.new(radix: 10, tweak: 'customers.card_number')
  encrypts :iban, deterministic: true,
                  encryptor: FF1::Encryptor.new(radix: 36, letter_case: :upper, tweak: 'customers.iban')
end

Customer.create!(card_number: '4111111111111111')
Customer.find_by(card_number: '4111111111111111') # works, FF1 is deterministic
```

`FF1::Encryptor.new` takes `radix:`, `alphabet:`, `letter_case:` and `tweak:`. Give each column its own tweak, so the same value stored in two columns doesn't encrypt to the same thing. The key comes from Rails' key provider, the deterministic key when `deterministic: true`.

FF1 can't tell a wrong key or a plaintext value from real ciphertext, so three Rails features don't apply:

* Key rotation with several keys, and envelope encryption. `FF1::Encryptor` raises a configuration error instead of guessing. To rotate, re-encrypt the column.
* `support_unencrypted_data` and `previous:` schemes. To encrypt existing plaintext, assign each value again: `record.card_number = record.card_number_before_type_cast; record.save!`.
* `encrypted_attribute?` only checks that the stored value has the right format.

## Upgrading from 1.x

1. **Re-encrypt:** 2.0 output differs from 1.x output for the same key and input. Until 1.x data is re-encrypted, the ActiveRecord integration reads it as `"[ENCRYPTED]"`.
2. **Read old values:** `FF1::Legacy::V1Cipher` decrypts 1.x values and cannot encrypt. 1.x stored string and text columns in text mode and numeric columns as digits:

   ```ruby
   require 'ff1/legacy/v1_cipher'

   old_cipher = FF1::Legacy::V1Cipher.new(key, 10)
   new_cipher = FF1::Cipher.new(key, 10)
   tweak = 'User:email'

   User.find_each do |user|
     raw = user.read_attribute(:email)
     next if raw.blank?

     user.update_column(:email, new_cipher.encrypt_text(old_cipher.decrypt_text(raw, tweak), tweak))
   end
   ```

   Values written in 1.x `:irreversible` mode cannot be recovered and need no migration.
3. **Short values:** inputs with fewer than one million possible values now raise, so 5-digit codes need padding or text mode.
4. **Radix 37 to 255:** string input now needs an `alphabet:`.
5. **Modes:** rename `:irreversible` to `:one_way`.

## Development

```bash
bundle install
bundle exec rspec
bundle exec rspec spec_rails   # boots a real Rails app
RAILS_VERSION=8.1 bundle update activerecord railties && bundle exec rspec
```

The suite runs all nine NIST FF1 sample vectors and all 450 FF3-1 vectors from NIST's ACVP server (`spec/fixtures/ff3_1_nist_acvp.json`, taken from [usnistgov/ACVP-Server](https://github.com/usnistgov/ACVP-Server) release v1.1.0.29). `spec/ff1_capitalone_cross_check_spec.rb` compares FF1 with 600 cases generated by Capital One's Go implementation. CI tests Ruby 3.2 to 4.0 against Rails 7.1 to 8.1.

`spec_rails/` boots a Rails application with the initializer that `rails generate ff1:install` writes, then tests `ff1_encrypt` and `FF1::Encryptor` with Rails' own encryption config, queries, validations and attribute filtering, and runs the generated migration. It runs in its own process because it owns the database connection.

`examples/rails_app/` is a minimal Rails 8 app with one `Customer` model that encrypts a card number and an IBAN. Run `bin/setup` inside it, then `bin/rails runner 'p Customer.first'`. CI does not run it; it is an example to read and try by hand.

`spec/ff1_property_spec.rb` also runs thousands of random round trips: AES-128, 192 and 256 keys, radix 2 to 65536, lengths from the minimum domain size up, random tweaks, every mode, letter case, custom alphabets and UTF-8 text, for both FF1 and FF3-1. Each run picks a new seed and prints it with any failure:

```bash
FF1_SEED=1234 bundle exec rspec spec/ff1_property_spec.rb             # replay a failure
FF1_PROPERTY_CASES=20000 bundle exec rspec spec/ff1_property_spec.rb  # run more cases
```

## References

- [NIST SP 800-38G](https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-38G.pdf), Methods for Format-Preserving Encryption
- [NIST SP 800-38G Revision 1, initial public draft](https://csrc.nist.gov/pubs/sp/800/38/g/r1/ipd), which specifies FF3-1
- [NIST SP 800-38G Revision 1, second public draft](https://csrc.nist.gov/pubs/sp/800/38/g/r1/2pd)

## License

MIT, see [LICENSE](LICENSE).
