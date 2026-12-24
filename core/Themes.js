// Switch Theme, for Omarchy's themes. The rows come from Omarchy's own picker
// (`omarchy-theme-switcher --print-rows`: "<preview>\t<thumbnail>" per theme,
// the preview named <slug>.<ext>), so Hatchway lists exactly what it lists.

// "tokyo-night" → "Tokyo Night", as omarchy-theme-list prints it.
function displayName(slug) { return slug.split("-").map((word) => word.charAt(0).toUpperCase() + word.slice(1)).join(" ") }

function parseRows(text) {
  return text.split("\n").filter(Boolean).map((line) => {
    const [preview, thumbnail] = line.split("\t"), slug = preview.split("/").pop().replace(/\.[^.]+$/, "")
    // A video preview can't show in an Image; the thumbnail is its first frame.
    return { slug: slug, name: displayName(slug), image: /\.(mp4|m4v|mov|webm|mkv|avi)$/i.test(preview) ? thumbnail || "" : preview }
  }).sort((a, b) => a.name.localeCompare(b.name))
}

function sections(themes, current, query) {
  const needle = query.trim().toLowerCase()
  const rows = themes.filter((t) => t.name.toLowerCase().includes(needle) || t.slug.includes(needle))
    .map((t) => ({ id: "theme:" + t.slug, title: t.name, typeLabel: t.slug === current ? "Current" : "", checked: t.slug === current }))
  return rows.length ? [{ id: "themes", title: "", rows: rows }] : []
}

function detail(theme, current) {
  return {
    text: "", image: theme.image,
    info: [{ label: "Theme", value: theme.name }].concat(theme.slug === current ? [{ label: "Status", value: "Current theme" }] : [])
  }
}

function actionsFor(theme, current) {
  return [{ id: "open", title: theme.slug === current ? "Reapply Theme" : "Apply Theme", shortcut: "↵", section: "primary", icon: "theme" }]
}
