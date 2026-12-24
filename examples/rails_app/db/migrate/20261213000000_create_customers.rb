# frozen_string_literal: true

# Creates the customers table for the ff1 example app.
class CreateCustomers < ActiveRecord::Migration[8.0]
  def change
    create_table :customers do |t|
      t.string :card_number
      t.string :iban

      t.timestamps
    end
  end
end
