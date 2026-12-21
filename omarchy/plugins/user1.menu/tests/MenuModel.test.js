const test = require("node:test")
const assert = require("node:assert/strict")
const MenuModel = require("../MenuModel.js")

test("search results from different menu levels share one sorted list", function() {
  const items = {
    root: { id: "root", parent: "" },
    direct: { id: "direct", parent: "root", kind: "action", icon: "", label: "Direct", action: "run-direct" },
    group: { id: "group", parent: "root", kind: "menu", icon: "", label: "Group" },
    nested: { id: "nested", parent: "group", kind: "action", icon: "", label: "Nested", action: "run-nested" }
  }
  const order = ["root", "direct", "group", "nested"]
  const rows = [
    MenuModel.displayRow(items, order, {}, {}, items.direct, "", 2),
    MenuModel.displayRow(items, order, {}, {}, items.nested, "", 1)
  ]

  const results = MenuModel.sortSearchRows(rows)

  assert.deepEqual(results.map(function(row) { return row.itemId }), ["nested", "direct"])
  assert.equal(results.every(function(row) { return !Object.hasOwn(row, "section") }), true)
})
