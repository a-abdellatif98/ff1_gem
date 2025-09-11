Gem::Specification.new do |spec|
  spec.name          = 'ff1'
  spec.version       = '1.0.0'
  spec.authors       = ['FF1 Gem']
  spec.email         = ['ahmed.abdelatife@gmail.com']

  spec.summary       = 'FF1 Format Preserving Encryption implementation'
  spec.description   = 'A Ruby implementation of the FF1 Format Preserving Encryption algorithm from NIST SP 800-38G'
  spec.homepage      = 'https://github.com/a-abdellatif98/ff1'
  spec.license       = 'MIT'

  spec.files         = Dir['lib/**/*', 'spec/**/*', 'examples/**/*', 'README.md', 'LICENSE', 'CHANGELOG.md',
                           'IMPLEMENTATION.md', 'DEMO.md']
  spec.bindir        = 'exe'
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.required_ruby_version = '>= 2.7.0'

  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rspec', '~> 3.0'
end
