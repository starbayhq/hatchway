// Keep existing delegates alive across search answers, as Flea 0.3.12's StableModel does for listings.
function update(model, next) {
  next.slice(0, model.count).forEach((row, i) => {
    const old = model.get(i)
    if (Object.keys(row).some((role) => old[role] !== row[role])) model.set(i, row)
  })
  if (model.count > next.length) model.remove(next.length, model.count - next.length)
  if (model.count < next.length) model.append(next.slice(model.count))
}

// ListModel.get returns a mutable handle, so selection must keep a separate value.
function snapshot(model, index) {
  return index >= 0 && index < model.count ? Object.assign({}, model.get(index)) : null
}

// The model's rows for a view's sections (Feature.viewSpec): titles, then an
// "item" per candidate, or in a grid a line of "cells". Every row has every role.
function layout(sections, spec) {
  const out = []
  let under = ""
  function add(kind, id, c, cells) {
    out.push({
      rowKind: kind, itemId: id, title: c.title || "", subtitle: c.subtitle || "", typeLabel: c.typeLabel || "",
      glyph: c.glyph || "", glyphFont: c.glyphFont || "", iconName: c.iconName || "", iconless: !!spec.iconless,
      alias: c.alias || "", hotkey: c.hotkey || "", completion: c.completion || "",
      // No star on what is already under Favorites.
      checked: !!c.checked, disabled: !!c.disabled, favorite: (typeof c.favoriteOrder === "number" && under !== "favorites") || !!c.pinned,
      calcInput: c.calcInput || "", calcInputCaption: c.calcInputCaption || "", calcResult: c.calcResult || "", calcResultCaption: c.calcResultCaption || "",
      argsJson: c.arguments ? JSON.stringify(c.arguments) : "[]", cellsJson: cells ? JSON.stringify(cells) : ""
    })
  }
  const grid = spec.layout === "grid"
  sections.forEach((section, n) => {
    under = section.id
    if (section.title || n > 0 || grid) add("section", "section:" + section.id, { title: section.title })
    if (!grid) section.rows.forEach((c) => add(c.kind === "calculator" ? "calculator" : "item", c.id, c))
    else for (let i = 0; i < section.rows.length; i += spec.columns)
      add("cells", "line:" + out.length, {}, section.rows.slice(i, i + spec.columns).map((c) => ({ id: c.id, symbol: c.symbol, title: c.title })))
  })
  return out
}

// Where the row or cell with this id is: {index, column}, index -1 if nowhere.
function find(rows, id) {
  for (let i = 0; id && i < rows.length; i++) {
    if (rows[i].itemId === id) return { index: i, column: 0 }
    const column = rows[i].cellsJson ? JSON.parse(rows[i].cellsJson).findIndex((c) => c.id === id) : -1
    if (column >= 0) return { index: i, column: column }
  }
  return { index: -1, column: 0 }
}

if (typeof module !== "undefined") module.exports = { update, snapshot, layout, find }
