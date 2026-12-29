// Keep existing delegates alive across search answers, as Flea 0.3.12's StableModel does for listings.
function update(model, next) {
  const count = model.count, shared = Math.min(count, next.length)
  // layout gives every row the same roles, including section headers.
  const roles = shared && Object.keys(next[0])
  for (let i = 0; i < shared; i++) {
    const old = model.get(i), row = next[i]
    for (let j = 0; j < roles.length; j++) {
      const role = roles[j]
      if (old[role] !== row[role]) { model.set(i, row); break }
    }
  }
  if (count > next.length) model.remove(next.length, count - next.length)
  if (count < next.length) model.append(count ? next.slice(count) : next)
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
      rowKind: kind, itemId: id, title: c.title || "", subtitle: c.displaySubtitle || c.subtitle || "", typeLabel: c.typeLabel || "",
      glyph: c.glyph || "", glyphFont: c.glyphFont || "", iconName: c.iconName || "", iconless: !!spec.iconless,
      alias: c.alias || "", hotkey: c.hotkey || "", completion: c.completion || "", targetKey: c.targetKey || c.url || "",
      checked: !!c.checked, disabled: !!c.disabled, risky: under === "guesses" || !!c.manual, fallback: under === "fallback-commands",
      // No star on what is already under Favorites.
      favorite: (typeof c.favoriteOrder === "number" && under !== "favorites") || !!c.pinned,
      calcInput: c.calcInput || "", calcInputCaption: c.calcInputCaption || "", calcResult: c.calcResult || "", calcResultCaption: c.calcResultCaption || "",
      argsJson: c.arguments?.length ? JSON.stringify(c.arguments) : "[]", cellsJson: cells ? JSON.stringify(cells) : ""
    })
  }
  const grid = spec.layout === "grid"
  sections.forEach((section, n) => {
    under = section.id
    if (section.title || n > 0 || grid) add("section", "section:" + section.id, { title: section.title })
    if (!grid) section.rows.forEach((c) => add(c.kind === "calculator" ? "calculator" : "item", c.id, c))
    else for (let i = 0; i < section.rows.length; i += spec.columns) {
      const cells = [], end = Math.min(i + spec.columns, section.rows.length)
      for (let j = i; j < end; j++) {
        const c = section.rows[j]
        cells.push({ id: c.id, symbol: c.symbol, title: c.title })
      }
      add("cells", "line:" + out.length, {}, cells)
    }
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
