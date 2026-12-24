# frozen_string_literal: true

require_relative 'lib/ff1/version'

Gem::Specification.new do |spec|
  spec.name          = 'ff1'
  spec.version       = FF1::VERSION
  spec.authors       = ['Ahmed Abdellatif']
  spec.email         = ['ahmed.abdelatife@gmail.com']

  spec.summary       = 'FF1 format-preserving encryption (NIST SP 800-38G) for Ruby and ActiveRecord'
  spec.description   = <<~DESC
    FF1 format-preserving encryption as specified in NIST SP 800-38G, tested against all nine
    NIST sample vectors. Encrypts digits, alphanumerics or any alphabet into values of the same
    length and format. Also offers a keyed one-way mode and an optional ActiveRecord integration.
  DESC

  spec.homepage      = 'https://github.com/a-abdellatif98/ff1_gem'
  spec.license       = 'MIT'

  spec.metadata = {
    'bug_tracker_uri' => 'https://github.com/a-abdellatif98/ff1_gem/issues',
    'changelog_uri' => 'https://github.com/a-abdellatif98/ff1_gem/blob/main/CHANGELOG.md',
    'documentation_uri' => 'https://github.com/a-abdellatif98/ff1_gem/blob/main/README.md',
    'github_repo' => 'ssh://github.com/a-abdellatif98/ff1_gem',
    'homepage_uri' => 'https://github.com/a-abdellatif98/ff1_gem',
    'source_code_uri' => 'https://github.com/a-abdellatif98/ff1_gem'
  }

  spec.files = Dir[
    'lib/**/*',
    'examples/**/*',
    'README.md',
    'LICENSE',
    'CHANGELOG.md'
  ].reject do |file|
    # Local artifacts from running the example Rails app are not gem files.
    file.start_with?('examples/rails_app/log/', 'examples/rails_app/tmp/') ||
      file.match?(%r{\Aexamples/rails_app/db/.*\.sqlite3})
  end

  spec.bindir        = 'exe'
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.required_ruby_version = '>= 3.2.0'

  # Runtime dependencies
  spec.add_dependency 'activerecord', '>= 7.1', '< 9'

  # Development dependencies
  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rspec', '~> 3.0'
  spec.add_development_dependency 'rubocop', '~> 1.0'
  spec.add_development_dependency 'railties', '>= 7.1', '< 9'
  spec.add_development_dependency 'sqlite3', '>= 1.4'
end
