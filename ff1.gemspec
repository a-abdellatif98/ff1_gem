# frozen_string_literal: true

require_relative 'lib/ff1/version'

Gem::Specification.new do |spec|
  spec.name          = 'ff1'
  spec.version       = FF1::VERSION
  spec.authors       = ['Ahmed Abdellatif']
  spec.email         = ['ahmed.abdelatife@gmail.com']

  spec.summary       = 'NIST-compliant FF1 Format Preserving Encryption with dual-mode operation and full text support'
  spec.description   = <<~DESC
    A Ruby implementation of the FF1 Format Preserving Encryption algorithm from NIST SP 800-38G.
    Features dual-mode operation: reversible encryption for active data and irreversible encryption#{' '}
    for GDPR compliance and secure data deletion while maintaining format and relationships.
    Now includes full UTF-8 text encryption support for arbitrary strings while preserving FF1 security properties.
  DESC

  spec.homepage      = 'https://github.com/a-abdellatif98/ff1_gem'
  spec.license       = 'MIT'

  spec.metadata = {
    'bug_tracker_uri' => 'https://github.com/a-abdellatif98/ff1_gem/issues',
    'changelog_uri' => 'https://github.com/a-abdellatif98/ff1/ff1_gem/main/CHANGELOG.md',
    'documentation_uri' => 'https://github.com/a-abdellatif98/ff1_gem/blob/main/README.md',
    'homepage_uri' => 'https://github.com/a-abdellatif98/ff1_gem',
    'source_code_uri' => 'https://github.com/a-abdellatif98/ff1_gem'
  }

  spec.files = Dir[
    'lib/**/*',
    'spec/**/*',
    'examples/**/*',
    'README.md',
    'LICENSE',
    'CHANGELOG.md',
    'IMPLEMENTATION.md',
    'DEMO.md',
    'DUAL_MODE.md'
  ]

  spec.bindir        = 'exe'
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.required_ruby_version = '>= 3.2.0'

  # Runtime dependencies
  spec.add_dependency 'activerecord', '~> 7.0'

  # Development dependencies
  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rspec', '~> 3.0'
  spec.add_development_dependency 'rubocop', '~> 1.0'
  spec.add_development_dependency 'sqlite3', '~> 2.1'
  spec.add_development_dependency 'railties', '~> 7.0'
end
