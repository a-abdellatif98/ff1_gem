# Changelog

All notable changes to the FF1 gem will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), 
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
