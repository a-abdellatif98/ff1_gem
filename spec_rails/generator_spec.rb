# frozen_string_literal: true

require_relative 'spec_helper'

RSpec.describe FF1::Generators::InstallGenerator do
  let(:destination) { Dir.mktmpdir('ff1_generator') }

  after { FileUtils.rm_rf(destination) }

  def run_generator(*args)
    described_class.start(args, destination_root: destination, quiet: true)
  end

  def migration_file
    files = Dir[File.join(destination, 'db', 'migrate', '*_add_ff1_columns_to_widgets.rb')]
    expect(files.length).to eq(1)
    files.first
  end

  def run_migration(path)
    load path
    migration = File.basename(path, '.rb').sub(/\A\d+_/, '').camelize.constantize
    migration.new.migrate(:up)
  ensure
    Object.send(:remove_const, migration.name) if migration
  end

  before do
    ActiveRecord::Base.connection.create_table(:widgets, force: true) { |t| t.string :name }
  end

  after { ActiveRecord::Base.connection.drop_table(:widgets, if_exists: true) }

  it 'is found by Rails as ff1:install' do
    expect(Rails::Generators.find_by_namespace('ff1:install')).to eq(described_class)
  end

  it 'writes an initializer that configures the key' do
    run_generator

    content = File.read(File.join(destination, 'config', 'initializers', 'ff1.rb'))
    expect(content).to include('FF1::ActiveRecord.configure')
    expect(content).to include('config.global_key')
  end

  it 'writes a migration that adds an indexed deleted_at column' do
    run_generator('Widget')
    run_migration(migration_file)

    connection = ActiveRecord::Base.connection
    expect(connection.column_exists?(:widgets, :deleted_at, :datetime)).to be(true)
    expect(connection.index_exists?(:widgets, :deleted_at)).to be(true)
  end

  it 'honours --deleted-at-column and --no-add-indexes' do
    run_generator('Widget', '--deleted-at-column=removed_at', '--no-add-indexes')
    run_migration(migration_file)

    connection = ActiveRecord::Base.connection
    expect(connection.column_exists?(:widgets, :removed_at, :datetime)).to be(true)
    expect(connection.indexes(:widgets)).to be_empty
  end

  it 'uses the current migration version' do
    run_generator('Widget')

    expect(File.read(migration_file)).to include("ActiveRecord::Migration[#{ActiveRecord::Migration.current_version}]")
  end
end
