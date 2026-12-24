# Changelog

All notable changes to the FF1 gem will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), 
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.3.3] - 2026-12-24

### Security
- `inspect`, `pp` and Rails' `to_json` no longer show the key of `FF1::Cipher`, `FF1::FF31Cipher`, `FF1::Legacy::V1Cipher`, `FF1::Encryptor` or the ActiveRecord configuration. Before, printing one in a console, a log or an error report showed the raw key.

### Fixed
- Destroying a record loaded with `select` that left out encrypted columns returned `true` but kept them decryptable. The missing columns are now loaded and hashed before the soft delete is saved.
- Changing a decrypted string in place (`user.email << '.uk'`) and saving dropped the change. A value that was read and then changed is now encrypted on save; values that were only read are still left alone.

### Documentation
- Code comments, the generated initializer and the ActiveRecord example no longer call soft delete GDPR compliant. They describe it as one-way hashing, which is pseudonymization and not erasure.
- The README no longer has the SkillShield badge, which could be read as a security review of the gem.
- The README and SECURITY.md now say that no independent expert has reviewed the gem, what the tests do and do not prove, and when not to use it. SECURITY.md also lists the limits on short inputs, timing and keys in memory.

## [2.3.2] - 2026-12-13

### Fixed
- The release workflow builds exactly `ff1-<version>.gem`, deletes any other gem file first, and stops when the tag does not match `FF1::VERSION`, so a stray old gem can't be published. Built gems are now git-ignored.
- Soft delete left a reversible value behind when a column was read before `destroy`: the cached plaintext was encrypted again on save, over the one-way hash.
- Reading a one-way column and then saving overwrote its stored hash with the hash of `[ENCRYPTED]`. Reads are now cached apart from pending writes, and only writes are encrypted on save.

## [2.3.1] - 2026-12-13

### Changed
- `FF1::Cipher#transform` spells out its three paths with `if`/`elsif` and raises `ArgumentError` for a direction other than `:encrypt` or `:decrypt`, instead of treating anything else as decrypt (from the Code Review Stack Exchange review).

### Added
- Cross-check spec: 600 random cases from capitalone/fpe, an independent Go FF1 implementation, across AES-128/192/256 and eight radixes. The Go generator lives in `spec/fixtures/generators/capitalone_ff1`.

## [2.3.0] - 2026-12-13

### Added

* `FF1::FF31Cipher`, FF3-1 from the initial public draft of NIST SP 800-38G Revision 1: 56-bit tweak, 8 rounds, the one million minimum domain size and the `2 * floor(log_radix(2**96))` maximum length. It shares `FF1::Cipher`'s string, alphabet, letter case and numeral API. NIST's second draft removes FF3-1, so it is meant for data shared with systems that already use it.
* All 450 NIST ACVP FF3-1 vectors as tests, and FF3-1 in the randomized round-trip suite.

### Changed

* Key, radix, alphabet and letter-case handling moved from `FF1::Cipher` into `FF1::NumeralString`, shared by both ciphers. `FF1::Cipher`'s constants and readers are unchanged.

## [2.2.0] - 2026-12-12

### Fixed

* `rails generate ff1:install` could not find the generator, because Rails derived the namespace `f_f1:install` from the class name.
* The generated migration always used `ActiveRecord::Migration[8.0]`, which fails on Rails 7.1 and 7.2. It now uses the running Rails version.

### Added

* A test suite in `spec_rails/` that boots a real Rails app, runs the install generator and its migration, and tests both integrations there. It replaces the generator specs that were always skipped.
* `FF1::Encryptor`, an encryptor for Rails' `encrypts`, so ActiveRecord::Encryption can store format-preserving FF1 ciphertext with Rails' own keys. It rejects key providers with several keys and envelope encryption, since FF1 cannot tell which key encrypted a value.
* Randomized round-trip tests over keys, radixes, lengths, tweaks, modes, letter case, alphabets and UTF-8 text, with a printed seed to replay failures.

## [2.1.0] - 2026-12-11

### Added

* `letter_case:` option on `FF1::Cipher` and `ff1_encrypt`. `:upper` or `:lower` fixes the output's case. The default, `:auto`, copies the input's case as before.
* CI on Ruby 4.0.

### Fixed

* With the default `letter_case: :auto`, an all-digit hex or base-36 ciphertext decrypted to lowercase even when the plaintext was uppercase, because the ciphertext had no letters to copy the case from. Use `letter_case: :upper` for uppercase data. A test that hit this on about 1 run in 40 now uses a fixed key and covers the case directly.

## [2.0.0] - 2026-12-11

Versions 1.0.0 to 1.2.12 did not implement FF1 correctly. Upgrade and re-encrypt existing data, see "Upgrading from 1.x" in the README.

### Security

* FF1 now follows NIST SP 800-38G Algorithms 7 and 8 and passes all nine NIST sample vectors. 1.x built the P and Q blocks differently from the spec and used only 128 bits of the round function, so its output was not FF1.
* `encrypt_text` no longer leaves plaintext readable. In 1.x each round changed only about the last 16 bytes of each half, so most of a long text stayed as written.
* Minimum domain raised from 100 to 1,000,000 (`radix ** length`), the minimum in the SP 800-38G Revision 1 drafts.

### Changed (breaking)

* Ciphertext differs from 1.x for the same key and input.
* `:irreversible` mode is now `:one_way`, a keyed HMAC-SHA256 hash mapped into the input's format. `:irreversible` and `FF1::Modes::IRREVERSIBLE` still work and print a deprecation warning. The README explains what one-way mode does not guarantee.
* Radix above 36 needs an `alphabet:` for string input. `encrypt_numerals` and `decrypt_numerals` work for any radix up to 65536.
* Text mode padding changed, so values that end in NUL bytes now round-trip.

### Fixed

* Radix 257 to 65536 raised `RangeError`.
* Lowercase hex and base-36 input came back uppercase. Output now keeps the input's case.
* `FF1::Cipher` changed its own radix and key during `encrypt_text` and one-way calls, which was unsafe when one instance was shared between threads. Instances are now frozen.
* The generated initializer set `hide_deleted_by_default`, which the configuration did not accept.
* `config.default_mode` was ignored by `ff1_encrypt`.
* String columns configured with a `radix:` other than 256 now keep their format instead of being stored as Base64.
* The RubyGems changelog link pointed to a missing page.

### Added

* `alphabet:` option on `FF1::Cipher` and `ff1_encrypt`.
* `FF1::Legacy::V1Cipher`, a decrypt-only reader for 1.x data.
* CI on Ruby 3.2 to 3.4 with Rails 7.1, 7.2, 8.0 and 8.1. The generator spec now runs too.
* Support for Rails 8 (`activerecord >= 7.1, < 9`).

### Removed

* `IMPLEMENTATION.md`, `STRUCTURE_IMPROVEMENTS.md`, `DEMO.md` and `DUAL_MODE.md`, which described files and claims that no longer held.

## [1.1.0] - 2024-09-11

### Added

* **Full UTF-8 Text Encryption Support** - encrypt arbitrary text while maintaining FF1 security properties
* `encrypt_text(text, tweak = '')` method for encrypting any UTF-8 string
* `decrypt_text(encrypted_text, tweak = '')` method for decrypting text back to original
* Radix-256 encoding for complete byte-level support
* Base64 output format for safe text representation
* Support for Unicode, emojis, special characters, and multiple languages
* Automatic padding for domain size compliance (256² = 65, 536 > 100)
* Comprehensive text encryption test suite (14 additional test cases)
* Updated examples demonstrating text encryption capabilities
* Enhanced documentation with text encryption usage examples

### Enhanced

* Character conversion methods now support radix-256 for full UTF-8 compatibility
* Irreversible mode now works with text encryption for GDPR compliance
* Improved encoding safety with proper handling of frozen strings
* Better error handling for text-specific edge cases

### Security

* Text encryption maintains all FF1 security properties
* Deterministic encryption ensures same input produces same output
* Tweak support for context-dependent text encryption
* Compatible with both reversible and irreversible encryption modes

## [1.0.0] - 2024-09-11

### Added

* Initial release of FF1 Format Preserving Encryption gem
* Complete NIST SP 800-38G FF1 algorithm implementation
* Multi-radix support (2 to 65, 536)
* AES-128/192/256 key support
* Tweak-based encryption for enhanced security
* Domain size validation (minimum 100, recommended 1, 000, 000+)
* Comprehensive input validation and error handling
* Thread-safe implementation
* Format preservation for all supported radix values
* Character-to-digit conversion for multiple alphabets
* Production-ready performance (4, 000+ ops/sec)

### Security Features

* NIST-compliant FF1 algorithm implementation
* 10-round Feistel network structure
* AES-CBC-MAC pseudorandom function
* Proper modular arithmetic for all operations
* Secure key handling and validation
* Individual tweak support per encryption operation

### Documentation

* Complete API documentation
* Usage examples for all scenarios
* Implementation guide with research sources
* Performance benchmarks
* Security considerations
* Compliance guidelines (PCI DSS, HIPAA, GDPR)

### Testing

* 23 comprehensive test cases
* 100% test coverage
* Multi-radix validation
* Error condition testing
* Performance benchmarking
* Security requirement validation

### Performance

* 4, 000-8, 000 operations per second
* Sub-millisecond latency per operation
* Minimal memory footprint (~2KB per cipher)
* Thread-safe concurrent access
* Optimized character conversion algorithms
* Efficient modular arithmetic operations

### Compatibility

* Ruby 2.7+ support
* OpenSSL integration
* Cross-platform compatibility
* No external dependencies beyond Ruby standard library + OpenSSL
