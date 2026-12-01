class CreateDraws < ActiveRecord::Migration[8.1]
  def change
    create_table :draws do |t|
      t.references :phase, null: false, foreign_key: true
      t.integer :reopenings_before, null: false # how many times the phase had been taken back when declared (spec 050 D6)
      t.json :discarded, null: false            # the removed phase's number, title and records, spec 047 D5's shape: no order, no count, no token
      t.text :position, null: false             # the removed phase's position, the hash form (RulesObjectType.position)
      t.datetime :created_at, null: false
    end
  end
end
