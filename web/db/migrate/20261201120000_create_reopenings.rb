# One row each time the host reopens a revealed phase. Append-only: the model refuses update and destroy. It keeps the
# results the reopening replaced, the position they were adjudicated from, and a snapshot of what the removed phase held that is not
# secret. A new table, because a phase can be reopened more than once and each reopening keeps its own results.
class CreateReopenings < ActiveRecord::Migration[8.1]
  def change
    create_table :reopenings do |t|
      t.references :phase, null: false, foreign_key: true
      t.text :results, null: false # the replaced adjudication, in the gem's hash form (RulesObjectType.adjudication)
      t.text :position, null: false # the starting position when it was reopened, in the hash form (RulesObjectType.position)
      t.datetime :revealed_at, null: false # when the replaced results were revealed
      t.json :discarded, null: false # the snapshot of what the removed phase held: no count of orders, no order, no token
      t.datetime :created_at, null: false
    end
  end
end
